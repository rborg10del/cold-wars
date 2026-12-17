--!strict
--[[
	DamageService (ModuleScript, ServerScriptService.Server.Combat.DamageService)
	Auto-loaded. The ONLY place that lowers a Humanoid's health from combat.

	API:
		DamageService:ApplyDamage(info) -> (dealt: number, killed: boolean)
			info = {
				attacker: Player?,        -- nil for world/environment damage
				attackerModel: Model?,    -- NPC attacker (bots); used when attacker is nil
				victim: Model,            -- character model with a Humanoid
				amount: number,           -- already includes falloff + hit zone
				weaponId: string,         -- weapon / ability / status id for the kill feed
				zone: string?,            -- "Head" | "Body" | "Limb"
				source: string?,          -- "Bullet" | "Explosion" | "Status" | "Zone" | "Ability"
				position: Vector3?,       -- where it hit (damage indicator direction)
				silent: boolean?,         -- skip the attacker hitmarker (damage over time ticks)
			}
		DamageService:Heal(victim: Model, amount: number) -> healed
		DamageService.Killed: Signal(victimPlayer: Player?, killerPlayer: Player?, weaponId, assisters: {Player}, victimModel)
			-- fires when a PLAYER dies (killerPlayer is nil for bot/environment kills)
		DamageService.NpcKilled: Signal(victimModel, killerPlayer: Player?, weaponId)
			-- decoys / training dummies / bots (IsBot) dying; for modes that score NPC kills
		DamageService.Damaged: Signal(victimModel, attacker: Player?, amount, weaponId)

	Rules: spawn-protected targets take no damage; teammates take no damage unless
	CombatConfig.FriendlyFire; the victim's DamageTakenMultiplier attribute (set by
	StatusService for Mutated/Boosted) scales damage. Player attributes Kills/Deaths/
	Assists are kept up to date for the scoreboard.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Weapons.CombatConfig)
local Remotes = require(Shared.Net.Remotes)
local Signal = require(Shared.Util.Signal)
local Loader = require(Shared.Util.Loader)
local CombatUtil = require(script.Parent.CombatUtil)

local DamageService = {
	Priority = 30,
	Killed = Signal.new(),
	KillCredited = Signal.new(), -- (killer: Player, weaponId: string, zone: string?, victim: Model) for real kills only
	NpcKilled = Signal.new(),
	Damaged = Signal.new(),
}

type DamageRecord = { [Player]: { amount: number, time: number } }

local records: { [Model]: DamageRecord } = setmetatable({}, { __mode = "k" }) :: any
local deadHandled: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
-- Death recap: everything that hurt a player's current life, keyed by attacker name.
type RecapEntry = { name: string, team: string?, weaponId: string?, amount: number, hits: number, headshots: number }
local recaps: { [Model]: { [string]: RecapEntry } } = setmetatable({}, { __mode = "k" }) :: any

local feedbackRemote: RemoteEvent
local killFeedRemote: RemoteEvent

local function bumpStat(player: Player?, stat: string)
	if player and player.Parent then
		player:SetAttribute(stat, ((player:GetAttribute(stat) :: number?) or 0) + 1)
	end
end

local function displayName(model: Model): string
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		return player.DisplayName
	end
	local name = model:GetAttribute("DisplayName")
	return if type(name) == "string" then name else model.Name
end

local function handleDeath(victim: Model, killer: Player?, weaponId: string, zone: string?, killerModel: Model?)
	if deadHandled[victim] then
		return
	end
	deadHandled[victim] = true

	local victimPlayer = Players:GetPlayerFromCharacter(victim)
	local assisters: { Player } = {}
	local rec = records[victim]
	if rec then
		local now = os.clock()
		for player, entry in rec do
			if
				player ~= killer
				and player.Parent
				and now - entry.time <= CombatConfig.AssistWindow
				and entry.amount >= CombatConfig.AssistMinDamage
			then
				table.insert(assisters, player)
			end
		end
	end
	records[victim] = nil

	-- death recap for player victims: killer + who dealt what this life
	if victimPlayer then
		local entries = {}
		for _, e in (recaps[victim] or {}) :: { [string]: RecapEntry } do
			table.insert(entries, {
				name = e.name,
				team = e.team,
				weaponId = e.weaponId,
				amount = math.floor(e.amount + 0.5),
				hits = e.hits,
				headshots = e.headshots,
			})
		end
		table.sort(entries, function(a, b)
			return a.amount > b.amount
		end)
		local killerChar = if killer then killer.Character else killerModel
		local killerHumanoid = killerChar and killerChar:FindFirstChildOfClass("Humanoid")
		feedbackRemote:FireClient(victimPlayer, "death", {
			killer = if killer then killer.DisplayName elseif killerModel then displayName(killerModel) else nil,
			self = killer == victimPlayer,
			killerModel = if killer ~= victimPlayer then killerChar else nil, -- death cam follows it
			weaponId = weaponId,
			headshot = zone == "Head",
			killerHealth = if killerHumanoid and killerHumanoid.Health > 0
				then math.ceil(killerHumanoid.Health)
				else nil,
			entries = entries,
		})
	end
	recaps[victim] = nil

	-- decoys and training dummies show in the kill feed but never count as kills
	local countsAsKill = not victim:GetAttribute("IsDecoy") and victim:GetAttribute("Team") ~= "Dummy"
	if killer and killer ~= victimPlayer and countsAsKill then
		bumpStat(killer, "Kills")
		DamageService.KillCredited:Fire(killer, weaponId, zone, victim)
	end
	if victimPlayer then
		bumpStat(victimPlayer, "Deaths")
	end
	for _, p in assisters do
		bumpStat(p, "Assists")
	end

	local killerTeam = if killer
		then killer:GetAttribute("Team")
		elseif killerModel then CombatUtil.teamOf(killerModel)
		else nil
	killFeedRemote:FireAllClients({
		killer = if killer then killer.DisplayName elseif killerModel then displayName(killerModel) else nil,
		killerTeam = killerTeam,
		victim = displayName(victim),
		victimTeam = CombatUtil.teamOf(victim),
		weaponId = weaponId,
		headshot = zone == "Head",
		assists = #assisters,
	})
	if killer and killer ~= victimPlayer then
		feedbackRemote:FireClient(
			killer,
			"kill",
			{ victim = displayName(victim), headshot = zone == "Head", weaponId = weaponId }
		)
	end
	for _, p in assisters do
		feedbackRemote:FireClient(p, "assist", { victim = displayName(victim) })
	end

	if victimPlayer then
		DamageService.Killed:Fire(victimPlayer, killer, weaponId, assisters, victim)
	end
	if not victimPlayer then
		DamageService.NpcKilled:Fire(victim, killer, weaponId)
	end
end

-- Flinch broadcast + stagger on big hits (CombatConfig.HitReactions).
local lastFlinch: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local staggerImmuneUntil: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local pendingStrength: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local hitReactionRemote: UnreliableRemoteEvent? = nil

local function hitReaction(victim: Model, source: Model?, amount: number, info: any)
	local cfg = CombatConfig.HitReactions
	if info.silent then
		return
	end
	local now = os.clock()
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local staggered = false
	if amount >= cfg.StaggerDamage and now >= (staggerImmuneUntil[victim] or 0) then
		staggerImmuneUntil[victim] = now + cfg.StaggerImmunity
		staggered = true
		local okStatus, StatusService = pcall(Loader.get, "StatusService")
		if okStatus and StatusService then
			StatusService:Apply(victim, "Staggered", cfg.StaggerDuration)
		end
	end
	-- throttle broadcasts; hits inside the window accumulate into the next one
	local strength = (pendingStrength[victim] or 0) + amount * cfg.StrengthPerDamage
	if not staggered and now - (lastFlinch[victim] or 0) < cfg.BroadcastInterval then
		pendingStrength[victim] = strength
		return
	end
	pendingStrength[victim] = nil
	lastFlinch[victim] = now
	local from: Vector3? = nil
	local sourceRoot = if source then source:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if sourceRoot then
		from = sourceRoot.Position
	elseif typeof(info.position) == "Vector3" then
		from = info.position
	end
	local dir = if from then root.Position - from else -root.CFrame.LookVector
	dir = Vector3.new(dir.X, 0, dir.Z)
	dir = if dir.Magnitude > 1e-3 then dir.Unit else -root.CFrame.LookVector
	if not hitReactionRemote then
		hitReactionRemote = Remotes.unreliable(Remotes.Names.HitReaction)
	end
	(hitReactionRemote :: UnreliableRemoteEvent):FireAllClients(
		victim,
		math.min(strength, cfg.MaxStrength),
		dir,
		info.zone,
		staggered
	)
end

function DamageService:ApplyDamage(info: any): (number, boolean)
	local victim: Model = info.victim
	if not victim or not victim.Parent then
		return 0, false
	end
	local humanoid = victim:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return 0, false
	end
	if victim:GetAttribute("SpawnProtected") then
		return 0, false
	end

	local attacker: Player? = info.attacker
	local attackerModel: Model? = if attacker then nil else info.attackerModel
	local isSelf = (attacker ~= nil and attacker.Character == victim) or attackerModel == victim
	if attacker and not isSelf then
		local team = attacker:GetAttribute("Team")
		if not CombatUtil.canDamage(if type(team) == "string" then team else nil, victim) then
			return 0, false
		end
	elseif attackerModel and not isSelf then
		if not CombatUtil.canDamage(CombatUtil.teamOf(attackerModel), victim) then
			return 0, false
		end
	end

	local amount = math.max(0, info.amount :: number)
	local mult = victim:GetAttribute("DamageTakenMultiplier")
	if type(mult) == "number" then
		amount *= mult
	end
	amount = math.min(amount, humanoid.Health)
	if amount <= 0 then
		return 0, false
	end

	humanoid.Health -= amount
	local killed = humanoid.Health <= 0

	local source = if attacker then attacker.Character else attackerModel
	if source and not isSelf and Players:GetPlayerFromCharacter(victim) then
		local name = if attacker then attacker.DisplayName else displayName(source)
		local log = recaps[victim]
		if not log then
			log = {}
			recaps[victim] = log
		end
		local e = log[name]
		if not e then
			e = { name = name, team = CombatUtil.teamOf(source), weaponId = nil, amount = 0, hits = 0, headshots = 0 }
			log[name] = e
		end
		e.amount += amount
		e.hits += 1
		e.weaponId = info.weaponId or e.weaponId
		if info.zone == "Head" then
			e.headshots += 1
		end
	end

	if attacker and not isSelf then
		local rec = records[victim]
		if not rec then
			rec = {}
			records[victim] = rec
		end
		local entry = rec[attacker]
		if not entry then
			entry = { amount = 0, time = 0 }
			rec[attacker] = entry
		end
		entry.amount += amount
		entry.time = os.clock()
		victim:SetAttribute("LastAttacker", attacker.UserId)

		if not info.silent then
			feedbackRemote:FireClient(attacker, "hit", {
				damage = math.floor(amount + 0.5),
				zone = info.zone,
				killed = killed,
				position = info.position,
			})
		end
	end

	local victimPlayer = Players:GetPlayerFromCharacter(victim)
	if victimPlayer then
		local fromPos: Vector3? = nil
		if source then
			local root = source:FindFirstChild("HumanoidRootPart") :: BasePart?
			fromPos = if root then root.Position else nil
		end
		feedbackRemote:FireClient(victimPlayer, "damaged", {
			amount = math.floor(amount + 0.5),
			from = fromPos or info.position,
			source = info.source,
		})
	end

	if not killed then
		hitReaction(victim, source, amount, info)
	end

	self.Damaged:Fire(victim, attacker, amount, info.weaponId)

	if killed then
		-- Damage-over-time kills credit the last real attacker.
		local killer = attacker
		if not killer then
			local lastId = victim:GetAttribute("LastAttacker")
			killer = if type(lastId) == "number" then Players:GetPlayerByUserId(lastId) else nil
		end
		handleDeath(victim, killer, info.weaponId or "Unknown", info.zone, if killer then nil else attackerModel)
	end
	return amount, killed
end

function DamageService:Heal(victim: Model, amount: number): number
	local humanoid = victim:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return 0
	end
	local healed = math.min(amount, humanoid.MaxHealth - humanoid.Health)
	if healed > 0 then
		humanoid.Health += healed
	end
	return healed
end

function DamageService:Init()
	feedbackRemote = Remotes.event(Remotes.Names.CombatFeedback)
	-- Make sure the shared combat folders exist before anything raycasts or clients wait on them.
	CombatUtil.folder("CombatNPCs")
	CombatUtil.folder("CombatObjects")
	CombatUtil.folder("CombatFx")
	killFeedRemote = Remotes.event(Remotes.Names.KillFeed)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("Kills", 0)
		player:SetAttribute("Deaths", 0)
		player:SetAttribute("Assists", 0)
	end)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Kills") == nil then
			player:SetAttribute("Kills", 0)
			player:SetAttribute("Deaths", 0)
			player:SetAttribute("Assists", 0)
		end
	end
end

-- Catch deaths not caused by DamageService (falling into the void, map hazards, resets).
function DamageService:Start()
	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid then
			humanoid.Died:Once(function()
				-- deferred so a DamageService kill (handled synchronously) always wins
				task.defer(function()
					if not deadHandled[character] then
						handleDeath(character, nil, "Environment", nil)
					end
				end)
			end)
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(watch)
		if player.Character then
			task.spawn(watch, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
end

return DamageService
