--!strict
--[[
	AbilityService (ModuleScript, ServerScriptService.Server.Combat.AbilityService)
	Auto-loaded. Server authority for abilities (data in Shared/Weapons/Abilities).

	Client sends AbilityUse(abilityId). The server checks: rate limit, alive, the ability
	is the one in the player's loadout, and the per-player cooldown. Then it runs the
	effect and answers CombatFeedback("ability", { id, readyIn }) so the HUD cooldown is
	always the server's.

	Kinds:
		SelfHeal    heal over time + cleanse negative statuses (and allies within allyRadius)
		SelfStatus  apply a status (Mutated, Boosted) to yourself
		Barrier     destructible wall in workspace.CombatObjects (Health, Team attributes)
		Trap        proximity pod; bursts into a zone + status when an enemy gets close
		Decoy       fake running copy of the player in workspace.CombatNPCs

	API:
		AbilityService:UseForBot(model, team, abilityId, className?) -> used   (BotService)
		AbilityService:ResetCooldowns(player)
		AbilityService:GetReadyIn(player) -> seconds
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local Abilities = require(Shared.Weapons.Abilities)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local CombatUtil = require(script.Parent.CombatUtil)

local AbilityService = { Priority = 60 }

local readyAt: { [Player]: number } = {}
-- keyed by Player, or by the bot Model for bot-owned objects
local active: { [any]: { [string]: { Instance } } } = setmetatable({}, { __mode = "k" }) :: any
local feedbackRemote: RemoteEvent
local allowUse = CombatUtil.rateLimiter(CombatConfig.RateLimits.Ability.rate, CombatConfig.RateLimits.Ability.burst)

-- Who is using an ability: a player or a combat bot (BotService).
type Actor = {
	player: Player?,
	model: Model,
	key: any,
	team: string?,
	userId: number,
	name: string,
	displayName: string,
	strain: string?,
	class: string?,
}

local function teamOf(player: Player): string?
	local t = player:GetAttribute("Team")
	return if type(t) == "string" then t else nil
end

local function track(key: any, id: string, inst: Instance, maxActive: number)
	local perPlayer = active[key]
	if not perPlayer then
		perPlayer = {}
		active[key] = perPlayer
	end
	local list = perPlayer[id]
	if not list then
		list = {}
		perPlayer[id] = list
	end
	for i = #list, 1, -1 do
		if not list[i].Parent then
			table.remove(list, i)
		end
	end
	while #list >= maxActive do
		local oldest = table.remove(list, 1)
		if oldest then
			oldest:Destroy()
		end
	end
	table.insert(list, inst)
end

-- Ground point in front of the player (raycast down), for placing objects.
local function placement(character: Model, forward: number): CFrame?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 then
		look = Vector3.new(0, 0, -1)
	end
	look = look.Unit
	local target = root.Position + look * forward
	local params = CombatUtil.worldParams()
	local down = Workspace:Raycast(target + Vector3.new(0, 3, 0), Vector3.new(0, -20, 0), params)
	local ground = if down then down.Position else target - Vector3.new(0, 3, 0)
	return CFrame.lookAt(ground, ground + look)
end

local function combatPart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = false
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- ===== effects =====

local Effects: { [string]: (Actor, Model, any) -> boolean } = {}

Effects.SelfHeal = function(actor, character, def)
	local DamageService = Loader.get("DamageService")
	local StatusService = Loader.get("StatusService")
	-- the caster, plus living allies within allyRadius (team medics)
	local patients: { Model } = { character }
	local radius: number? = def.allyRadius
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if radius and root then
		for _, other in CombatUtil.targets() do
			local otherRoot = other:FindFirstChild("HumanoidRootPart") :: BasePart?
			if
				other ~= character
				and otherRoot
				and CombatUtil.teamOf(other) == actor.team
				and (otherRoot.Position - root.Position).Magnitude <= radius
			then
				table.insert(patients, other)
			end
		end
	end
	for _, patient in patients do
		StatusService:Cleanse(patient, true)
	end
	local duration = def.duration or 3
	local perTick = (def.heal or 50) / (duration / 0.25)
	task.spawn(function()
		local elapsed = 0
		while elapsed < duration do
			for _, patient in patients do
				if CombatUtil.isAlive(patient) then
					DamageService:Heal(patient, perTick)
				end
			end
			task.wait(0.25)
			elapsed += 0.25
		end
	end)
	return true
end

Effects.SelfStatus = function(actor, character, def)
	Loader.get("StatusService"):Apply(character, def.status, def.duration or 6, 1, actor.player, def.id)
	return true
end

Effects.Barrier = function(actor, character, def)
	local cf = placement(character, 6)
	if not cf then
		return false
	end
	local size: Vector3 = def.size or Vector3.new(9, 7, 1)
	local model = Instance.new("Model")
	model.Name = def.id
	model:SetAttribute("Health", def.health or 350)
	model:SetAttribute("MaxHealth", def.health or 350)
	model:SetAttribute("Team", actor.team)
	model:SetAttribute("Owner", actor.userId)
	local wall = combatPart({
		Name = "Wall",
		Size = size,
		CFrame = cf * CFrame.new(0, size.Y / 2, 0),
		Color = def.color,
		Material = Enum.Material.ForceField,
		Transparency = 0.15,
		CanCollide = true,
	})
	wall.Parent = model
	-- antibody "Y" emblems so it reads as biological (skipped when def.emblems == false)
	for i = -1, if def.emblems == false then -2 else 1 do
		local stem = combatPart({
			Size = Vector3.new(0.3, size.Y * 0.35, 0.2),
			CFrame = wall.CFrame * CFrame.new(i * size.X * 0.3, -size.Y * 0.1, -size.Z / 2 - 0.1),
			Color = Color3.new(1, 1, 1),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
		})
		stem.Parent = model
		for side = -1, 1, 2 do
			local arm = combatPart({
				Size = Vector3.new(0.3, size.Y * 0.25, 0.2),
				CFrame = wall.CFrame
					* CFrame.new(i * size.X * 0.3 + side * 0.45, size.Y * 0.17, -size.Z / 2 - 0.1)
					* CFrame.Angles(0, 0, math.rad(-side * 35)),
				Color = Color3.new(1, 1, 1),
				Material = Enum.Material.Neon,
				CanCollide = false,
				CanQuery = false,
			})
			arm.Parent = model
		end
	end
	model.PrimaryPart = wall
	model.Parent = CombatUtil.folder("CombatObjects")
	-- visual damage feedback
	model:GetAttributeChangedSignal("Health"):Connect(function()
		local hp = model:GetAttribute("Health") :: number
		wall.Transparency = 0.15 + 0.6 * (1 - math.clamp(hp / (def.health or 350), 0, 1))
	end)
	track(actor.key, def.id, model, def.maxActive or 1)
	task.delay(def.duration or 12, function()
		if model.Parent then
			model:Destroy()
		end
	end)
	return true
end

Effects.Trap = function(actor, character, def)
	local cf = placement(character, 3)
	if not cf then
		return false
	end
	local team = actor.team
	local pod = Instance.new("Model")
	pod.Name = "InfectiousTrap"
	pod:SetAttribute("Health", 30)
	pod:SetAttribute("Team", team)
	pod:SetAttribute("Owner", actor.userId)
	local core = combatPart({
		Name = "Pod",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.6,
		CFrame = cf * CFrame.new(0, 0.6, 0),
		Color = def.color,
		Material = Enum.Material.Neon,
		Transparency = 0.25,
		CanCollide = false,
	})
	core.Parent = pod
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2
		local spike = combatPart({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9, 0.15, 0.15),
			CFrame = core.CFrame * CFrame.Angles(0, a, math.rad(40)) * CFrame.new(0.7, 0, 0),
			Color = Color3.fromRGB(120, 40, 140),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
		})
		spike.Parent = pod
	end
	local light = Instance.new("PointLight")
	light.Color = def.color
	light.Range = 6
	light.Brightness = 1
	light.Parent = core
	pod.PrimaryPart = core
	pod.Parent = CombatUtil.folder("CombatObjects")
	track(actor.key, def.id, pod, def.maxActive or 2)

	local expires = os.clock() + (def.duration or 60)
	task.spawn(function()
		while pod.Parent and os.clock() < expires do
			for _, target in CombatUtil.targets() do
				local root = target:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and target ~= actor.model and CombatUtil.canDamage(team, target) then
					if (root.Position - core.Position).Magnitude <= (def.radius or 6) then
						Loader.get("ZoneService"):Create(
							if actor.player and actor.player.Parent then actor.player else nil,
							team,
							def.id,
							core.Position,
							def.zone
						)
						pod:Destroy()
						return
					end
				end
			end
			-- pulse
			core.Transparency = 0.25 + 0.2 * math.sin(os.clock() * 4)
			task.wait(0.2)
		end
		if pod.Parent then
			pod:Destroy()
		end
	end)
	return true
end

Effects.Decoy = function(actor, character, def)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local team = actor.team or "Pathogen"
	local model =
		Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	model.Name = actor.name .. "_Decoy"
	model:SetAttribute("Team", team)
	model:SetAttribute("DisplayName", actor.displayName)
	model:SetAttribute("IsDecoy", true)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.MaxHealth = def.health or 40
	humanoid.Health = def.health or 40
	humanoid.WalkSpeed = 22
	humanoid.BreakJointsOnDeath = false

	-- reuse the faction body so it is indistinguishable at a glance
	local visuals = ServerScriptService:FindFirstChild("Server")
	visuals = visuals and visuals:FindFirstChild("Characters")
	local module = visuals and visuals:FindFirstChild("CharacterVisuals")
	if module and module:IsA("ModuleScript") then
		pcall(function()
			local strain = actor.strain
			local class = actor.class
			local visualsModule = require(module) :: any
			visualsModule.apply(
				model,
				team,
				if type(strain) == "string" then strain else nil,
				if type(class) == "string" then class else nil
			)
		end)
	end
	-- carry a copy of the player's weapon model
	local weapon = character:FindFirstChild("WeaponWorldModel")
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	model:PivotTo(root.CFrame * CFrame.new(1.5, 0, -1.5))
	if weapon and torso then
		local copy = weapon:Clone() :: Model
		local handle = copy.PrimaryPart
		local weld = handle and handle:FindFirstChildOfClass("Weld")
		if handle and weld then
			weld.Part0 = torso
			copy.Parent = model
		else
			copy:Destroy()
		end
	end
	model.Parent = CombatUtil.folder("CombatNPCs")
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local goal = root.Position + (if look.Magnitude > 0 then look.Unit else Vector3.new(0, 0, -1)) * 60
	humanoid:MoveTo(goal)
	task.delay(def.duration or 6, function()
		if model.Parent then
			model:Destroy()
		end
	end)
	humanoid.Died:Once(function()
		task.delay(0.5, function()
			if model.Parent then
				model:Destroy()
			end
		end)
	end)
	track(actor.key, def.id, model, 1)
	return true
end

-- ===== remote handling =====

local function onUse(player: Player, abilityId: any)
	if not allowUse(player) or type(abilityId) ~= "string" then
		return
	end
	local character = player.Character
	if not character or not CombatUtil.isAlive(character) then
		return
	end
	local def = Abilities[abilityId]
	local loadout = Loader.get("WeaponService"):GetLoadout(player)
	if not def or loadout.Ability ~= abilityId or def.faction ~= teamOf(player) then
		return
	end
	local now = os.clock()
	if now < (readyAt[player] or 0) then
		feedbackRemote:FireClient(player, "ability", { id = abilityId, readyIn = readyAt[player] - now })
		return
	end
	local effect = Effects[def.kind]
	if not effect then
		warn(`[AbilityService] no effect for kind '{def.kind}'`)
		return
	end
	local strain = player:GetAttribute(`Strain{teamOf(player)}`)
	local class = player:GetAttribute("Class")
	local actor: Actor = {
		player = player,
		model = character,
		key = player,
		team = teamOf(player),
		userId = player.UserId,
		name = player.Name,
		displayName = player.DisplayName,
		strain = if type(strain) == "string" then strain else nil,
		class = if type(class) == "string" then class else nil,
	}
	local ok, used = pcall(effect, actor, character, def)
	if not ok then
		warn(`[AbilityService] {abilityId} failed: {used}`)
		return
	end
	if used then
		readyAt[player] = now + def.cooldown
		feedbackRemote:FireClient(player, "ability", { id = abilityId, readyIn = def.cooldown, used = true })
	end
end

-- Bots (BotService): runs the ability effect for a bot model. The caller owns the cooldown.
function AbilityService:UseForBot(model: Model, team: string, abilityId: string, className: string?): boolean
	local def = Abilities[abilityId]
	local effect = def and Effects[def.kind]
	if not def or not effect or def.faction ~= team or not CombatUtil.isAlive(model) then
		return false
	end
	local label = model:GetAttribute("DisplayName")
	local actor: Actor = {
		player = nil,
		model = model,
		key = model,
		team = team,
		userId = 0,
		name = model.Name,
		displayName = if type(label) == "string" then label else model.Name,
		strain = nil,
		class = className,
	}
	local ok, used = pcall(effect, actor, model, def)
	if not ok then
		warn(`[AbilityService] bot {abilityId} failed: {used}`)
		return false
	end
	return used == true
end

function AbilityService:ResetCooldowns(player: Player)
	readyAt[player] = 0
	feedbackRemote:FireClient(player, "ability", { readyIn = 0 })
end

function AbilityService:GetReadyIn(player: Player): number
	return math.max(0, (readyAt[player] or 0) - os.clock())
end

function AbilityService:Init()
	feedbackRemote = Remotes.event(Remotes.Names.CombatFeedback)
	Remotes.event(Remotes.Names.AbilityUse).OnServerEvent:Connect(onUse)
end

function AbilityService:Start()
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
		local perPlayer = active[player]
		if perPlayer then
			for _, list in perPlayer do
				for _, inst in list do
					inst:Destroy()
				end
			end
		end
		active[player] = nil
	end)
	-- Fresh cooldowns every life (abilities are part of the spawn loadout).
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			readyAt[player] = 0
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
end

return AbilityService
