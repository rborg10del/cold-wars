--!strict
--[[
	UltimateService (ModuleScript, ServerScriptService.Server.Combat.UltimateService)
	Auto-loaded. Faction ultimates (Shared/Weapons/Ultimates): server-side charge meter and
	activation. The client only asks to fire (UltimateUse); the server checks the charge,
	that the player is alive and the match allows it, then runs the effect.

	Charge (player attribute UltCharge, 0..100) comes from damage dealt, kills, assists
	and a slow passive tick while alive. It survives death and resets at match end.
	Broadcast: UltimateUse S->all (ultId, position, userCharacter) for the client effect.

	API:
		UltimateService:AddCharge(player, amount)
		UltimateService:Reset(player?)       -- nil = everyone
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local Ultimates = require(Shared.Weapons.Ultimates)
local CombatUtil = require(script.Parent.CombatUtil)

local UltimateService = { Priority = 65 }

local remote: RemoteEvent
local feedbackRemote: RemoteEvent
local rate = CombatUtil.rateLimiter(2, 1)

local function charge(player: Player): number
	local c = player:GetAttribute("UltCharge")
	return if type(c) == "number" then c else 0
end

function UltimateService:AddCharge(player: Player, amount: number)
	if amount <= 0 or not player.Parent then
		return
	end
	local before = charge(player)
	local after = math.min(Ultimates.Charge.Max, before + amount)
	if after ~= before then
		player:SetAttribute("UltCharge", after)
		if before < Ultimates.Charge.Max and after >= Ultimates.Charge.Max then
			local ult = Ultimates.forFaction(player:GetAttribute("Team") :: string?)
			feedbackRemote:FireClient(player, "ult_ready", { name = if ult then ult.displayName else "ULTIMATE" })
		end
	end
end

function UltimateService:Reset(player: Player?)
	if player then
		player:SetAttribute("UltCharge", 0)
		return
	end
	for _, p in Players:GetPlayers() do
		p:SetAttribute("UltCharge", 0)
	end
end

local function cytokineStorm(player: Player?, character: Model, team: string?, ult: Ultimates.UltimateDef)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local origin = CombatUtil.eyePosition(character) or root.Position
	local DamageService = Loader.get("DamageService")
	local StatusService = Loader.get("StatusService")
	local params = CombatUtil.worldParams()
	for _, target in CombatUtil.targets() do
		local troot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not troot then
			continue
		end
		local distance = (troot.Position - root.Position).Magnitude
		if CombatUtil.teamOf(target) == team then
			if distance <= (ult.radius * 2 / 3) then
				DamageService:Heal(target, ult.healAllies or 0)
				if ult.allyStatus then
					StatusService:Apply(target, ult.allyStatus.kind, ult.allyStatus.duration, 1, player, ult.id)
				end
			end
		elseif distance <= ult.radius and ult.enemyStatus and CombatUtil.canDamage(team, target) then
			local aim = (CombatUtil.eyePosition(target) or troot.Position) - origin
			local hit = Workspace:Raycast(origin, aim, params)
			if not hit or hit.Instance:IsDescendantOf(target) then
				StatusService:Apply(target, ult.enemyStatus.kind, ult.enemyStatus.duration, 1, player, ult.id)
			end
		end
	end
end

local function outbreak(player: Player?, character: Model, team: string?, ult: Ultimates.UltimateDef)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local ProjectileService = Loader.get("ProjectileService")
	if ult.explosion then
		ProjectileService:Explode(player, team, ult.id, root.Position, {
			radius = ult.explosion.radius,
			damage = ult.explosion.damage,
			minDamage = ult.explosion.minDamage,
			selfDamageMultiplier = 0,
		}, nil, nil, if player then nil else character)
	end
	if ult.zone then
		Loader.get("ZoneService"):Create(player, team, ult.id, root.Position, ult.zone)
	end
end

local function run(player: Player?, character: Model, team: string?, ult: Ultimates.UltimateDef)
	if ult.id == "CytokineStorm" then
		cytokineStorm(player, character, team, ult)
	else
		outbreak(player, character, team, ult)
	end
end

-- Bots (BotService): fires the faction ultimate for a bot model. The caller decides when.
function UltimateService:UseForBot(model: Model, team: string): boolean
	local ult = Ultimates.forFaction(team)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not ult or not root or not CombatUtil.isAlive(model) then
		return false
	end
	remote:FireAllClients(ult.id, root.Position, model)
	run(nil, model, team, ult)
	return true
end

local function onUse(player: Player)
	if not rate(player) then
		return
	end
	local character = player.Character
	if not character or not CombatUtil.isAlive(character) or charge(player) < Ultimates.Charge.Max then
		return
	end
	local ult = Ultimates.forFaction(player:GetAttribute("Team") :: string?)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not ult or not root then
		return
	end
	-- using an ultimate ends spawn protection, like firing does
	local okChar, CharacterService = pcall(Loader.get, "CharacterService")
	if okChar and CharacterService and CharacterService.EndSpawnProtection then
		CharacterService:EndSpawnProtection(player)
	end
	player:SetAttribute("UltCharge", 0)
	remote:FireAllClients(ult.id, root.Position, character)
	local okAch, AchievementService = pcall(Loader.get, "AchievementService")
	if okAch and AchievementService then
		AchievementService:Bump(player, "UltimatesUsed")
	end
	run(player, character, player:GetAttribute("Team") :: string?, ult)
end

function UltimateService:Init()
	remote = Remotes.event(Remotes.Names.UltimateUse)
	feedbackRemote = Remotes.event(Remotes.Names.CombatFeedback)
	remote.OnServerEvent:Connect(onUse)
end

function UltimateService:Start()
	local cfg = Ultimates.Charge
	local DamageService = Loader.get("DamageService")
	DamageService.Damaged:Connect(function(victim: Model, attacker: Player?, amount: number)
		if attacker and attacker.Character ~= victim and victim:GetAttribute("Team") ~= "Dummy" then
			self:AddCharge(attacker, amount * cfg.PerDamage)
		end
	end)
	DamageService.KillCredited:Connect(function(killer: Player)
		self:AddCharge(killer, cfg.PerKill)
	end)
	DamageService.Killed:Connect(function(_victim, _killer, _weaponId, assisters: { Player }?)
		for _, p in (assisters or {}) :: { Player } do
			self:AddCharge(p, cfg.PerAssist)
		end
	end)

	Players.PlayerAdded:Connect(function(p)
		p:SetAttribute("UltCharge", 0)
		p:GetAttributeChangedSignal("Team"):Connect(function()
			p:SetAttribute("UltCharge", 0)
		end)
	end)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("UltCharge", p:GetAttribute("UltCharge") or 0)
	end
	local okMatch, MatchService = pcall(Loader.get, "MatchService")
	if okMatch and MatchService and MatchService.MatchEnded then
		MatchService.MatchEnded:Connect(function()
			self:Reset(nil)
		end)
	end

	task.spawn(function()
		while true do
			task.wait(1)
			for _, p in Players:GetPlayers() do
				local c = p.Character
				if c and CombatUtil.isAlive(c) and not c:GetAttribute("SpawnProtected") then
					self:AddCharge(p, cfg.PerSecond)
				end
			end
		end
	end)
end

return UltimateService
