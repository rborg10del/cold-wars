--!strict
--[[
	BotService (ModuleScript, ServerScriptService.Server.Combat.BotService)
	Auto-loaded. Server-side combat bots: R15 NPC soldiers in workspace.CombatNPCs that
	move, acquire targets with line of sight, and fire their class's real weapon from
	WeaponRegistry through DamageService (hitscan) or ProjectileService (launchers,
	cannons, grenades; drop-compensated aim). Used to fill empty teams while testing and
	by game modes (e.g. Survival waves).

	Behaviour (ticks at CombatConfig.Bots.TickRate):
	  * target: nearest living enemy (players or other-team bots) within SightRange with LOS
	  * reaction delay before the first shot at a new target
	  * aim error cone grows with distance and target speed; fires in bursts with the
	    weapon's real fire rate, magazine and reload time; respects falloff/hit zones
	  * movement: pathfinds toward its goal (SetGoal / objective) when idle, strafes and
	    keeps a preferred range per weapon category when fighting
	  * respawns at its team spawn after death when spawned with respawn = true

	API:
		BotService:Spawn(team, cframe?, className?, respawn?, tier?) -> Model
			tier: "Recruit" | "Regular" | "Veteran" | "Elite" (CombatConfig.Bots.Tiers);
			defaults to the team's SetDefaultTier value, else "Regular". Elites glow.
		BotService:SetDefaultTier(team, tier?)
		BotService:DespawnAll(team?)
		BotService:SetGoal(team, position?)      -- where idle bots of a team walk to
		BotService:Count(team?) -> number
		BotService.BotKilled: Signal(botModel, killerPlayer?)
]]

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local Signal = require(Shared.Util.Signal)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local WeaponTypes = require(Shared.Weapons.WeaponTypes)
local Ballistics = require(Shared.Weapons.Ballistics)
local Loadouts = require(Shared.Weapons.Loadouts)
local Abilities = require(Shared.Weapons.Abilities)
local ModelBuilder = require(Shared.Weapons.ModelBuilder)
local CombatUtil = require(script.Parent.CombatUtil)

type WeaponDef = WeaponTypes.WeaponDef

local BotService = {
	Priority = 150,
	BotKilled = Signal.new(),
}

type Bot = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	team: string,
	def: WeaponDef,
	mag: number,
	reloadingUntil: number,
	nextShot: number,
	burstLeft: number,
	target: Model?,
	targetSince: number,
	strafeDir: number,
	nextStrafe: number,
	nextPath: number,
	waypoints: { PathWaypoint },
	waypointIndex: number,
	pathing: boolean,
	respawn: boolean,
	className: string?,
	grenade: WeaponDef?,
	grenadesLeft: number,
	nextGrenade: number,
	tier: { [string]: number },
	tierName: string,
	ability: string?,
	nextAbility: number,
	nextUltimate: number,
}

local bots: { [Model]: Bot } = {}
local goals: { [string]: Vector3? } = {}
local defaultTiers: { [string]: string? } = {}
local shotFxRemote: UnreliableRemoteEvent
local counter = 0

local function loadoutFor(team: string, className: string?): any
	local classes = Loadouts.Classes[team]
	local loadout = if className and classes then classes[className] else nil
	if loadout and className then
		-- bots of option classes (Tank, Recon) pick one of the class's primaries
		local options = Loadouts.primaryOptions(team, className)
		if #options > 1 then
			loadout = Loadouts.withPrimary(team, className, options[math.random(#options)]) or loadout
		end
	end
	return loadout or Loadouts.Default[team]
end

local function botPrimary(team: string, className: string?): WeaponDef
	local def = WeaponRegistry.get(loadoutFor(team, className).Primary)
	if not def or (def.kind ~= "Hitscan" and def.kind ~= "Projectile") then
		def = WeaponRegistry.require(Loadouts.Default[team].Primary)
	end
	return def :: WeaponDef
end

local function preferredRange(def: WeaponDef): (number, number)
	if def.category == "Shotgun" then
		return 6, 18
	elseif def.category == "SMG" then
		return 12, 35
	elseif def.category == "Sniper" then
		return 80, 250
	elseif def.category == "Launcher" or def.category == "Cannon" then
		return 25, 65
	end
	return 25, 70
end

local function spawnCFrame(team: string): CFrame
	local ok, MapService = pcall(Loader.get, "MapService")
	if ok and MapService then
		local okSpawn, cf = pcall(MapService.GetSpawnCFrame, MapService, team)
		if okSpawn and typeof(cf) == "CFrame" then
			return cf
		end
	end
	return CFrame.new(0, 10, 0)
end

local function applyVisuals(model: Model, team: string, className: string?)
	local server = ServerScriptService:FindFirstChild("Server")
	local folder = server and server:FindFirstChild("Characters")
	local module = folder and folder:FindFirstChild("CharacterVisuals")
	if module and module:IsA("ModuleScript") then
		pcall(function()
			(require(module) :: any).apply(model, team, nil, className)
		end)
	end
end

local function attachWeapon(model: Model, def: WeaponDef)
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if not torso then
		return
	end
	local weapon = ModelBuilder.build(def, 0.9)
	weapon.Name = "WeaponWorldModel"
	local handle = weapon.PrimaryPart :: BasePart
	local offset = CFrame.new(0.5, 0.15, -0.8)
	weapon:PivotTo(torso.CFrame * offset)
	local weld = Instance.new("Weld")
	weld.Part0 = torso
	weld.Part1 = handle
	weld.C0 = offset
	weld.Parent = handle
	weapon.Parent = model
	model:SetAttribute("EquippedWeapon", def.id)
end

-- ===== perception =====

local function eye(bot: Bot): Vector3
	local head = bot.model:FindFirstChild("Head") :: BasePart?
	return if head then head.Position else bot.root.Position + Vector3.new(0, 1.5, 0)
end

local function canSee(bot: Bot, target: Model): boolean
	local part = (target:FindFirstChild("UpperTorso") or target:FindFirstChild("HumanoidRootPart")) :: BasePart?
	if not part then
		return false
	end
	local from = eye(bot)
	local hit = Workspace:Raycast(from, part.Position - from, CombatUtil.worldParams())
	return hit == nil
end

local function findTarget(bot: Bot): Model?
	local best: Model? = nil
	local bestDist = CombatConfig.Bots.SightRange
	for _, character in CombatUtil.targets() do
		-- decoys are valid targets: bots are always fooled by them
		if character == bot.model then
			continue
		end
		if character:GetAttribute("Team") == "Dummy" or not CombatUtil.canDamage(bot.team, character) then
			continue
		end
		if character:GetAttribute("SpawnProtected") then
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local d = (root.Position - bot.root.Position).Magnitude
			if d < bestDist and canSee(bot, character) then
				best = character
				bestDist = d
			end
		end
	end
	return best
end

-- ===== shooting =====

-- Launch direction that lands a round of the given speed/gravity on `to` (low arc).
-- Falls back to a 45 degree lob when the target is out of reach.
local function ballisticDirection(from: Vector3, to: Vector3, speed: number, gravityScale: number): Vector3
	local delta = to - from
	local g = Workspace.Gravity * gravityScale
	local flat = Vector3.new(delta.X, 0, delta.Z)
	local x = flat.Magnitude
	if g <= 0 or x < 1 then
		return delta.Unit
	end
	local y = delta.Y
	local v2 = speed * speed
	local disc = v2 * v2 - g * (g * x * x + 2 * y * v2)
	local angle = if disc >= 0 then math.atan((v2 - math.sqrt(disc)) / (g * x)) else math.rad(45)
	return (flat.Unit * math.cos(angle) + Vector3.yAxis * math.sin(angle)).Unit
end

local function launch(bot: Bot, def: WeaponDef, aimPos: Vector3, errorDeg: number)
	local spec = def.projectile :: any
	local origin = eye(bot)
	local dir = ballisticDirection(origin, aimPos, spec.speed, spec.gravityScale or 0)
	dir = Ballistics.pelletDirections(dir, errorDeg, 1, math.random(1, 2 ^ 30))[1]
	Loader.get("ProjectileService"):LaunchFromBot(
		bot.model,
		bot.team,
		def,
		origin + dir * 1.5,
		dir * spec.speed,
		CombatConfig.Bots.DamageMultiplier * bot.tier.Damage
	)
end

local function throwGrenade(bot: Bot, target: Model, now: number): boolean
	local cfg = CombatConfig.Bots
	local def = bot.grenade
	local troot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not def or not troot or bot.grenadesLeft <= 0 or now < bot.nextGrenade then
		return false
	end
	local distance = (troot.Position - bot.root.Position).Magnitude
	if distance < cfg.GrenadeMinRange or distance > cfg.GrenadeMaxRange then
		return false
	end
	bot.nextGrenade = now + cfg.GrenadeCooldown * (0.7 + math.random() * 0.6)
	if math.random() > cfg.GrenadeChance then
		return false
	end
	bot.grenadesLeft -= 1
	-- lead a little toward where the target is heading; the fuse gives them time to move
	local lead = troot.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * 0.6
	launch(bot, def, troot.Position + lead, cfg.AimErrorDeg * 2 * bot.tier.AimError)
	bot.nextShot = math.max(bot.nextShot, now + 0.6)
	return true
end

local function fire(bot: Bot, target: Model, now: number)
	local def = bot.def
	local cfg = CombatConfig.Bots
	local targetRoot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not targetRoot then
		return
	end
	-- aim at torso, sometimes the head
	local aimPart = (
		if math.random() < cfg.HeadshotChance * bot.tier.Headshot
			then target:FindFirstChild("Head")
			else target:FindFirstChild("UpperTorso")
	) :: BasePart?
	local aimPos = if aimPart then aimPart.Position else targetRoot.Position
	local origin = eye(bot)
	local distance = (aimPos - origin).Magnitude
	local targetSpeed = targetRoot.AssemblyLinearVelocity.Magnitude
	local errorDeg = (cfg.AimErrorDeg + distance * cfg.AimErrorPerStud + targetSpeed * cfg.AimErrorPerSpeed)
		* bot.tier.AimError
	local spread = def.spread.hip * 0.5 + errorDeg
	if def.kind == "Projectile" then
		-- splash weapons aim at the feet: a near miss still hurts
		local feet = targetRoot.Position - Vector3.new(0, 2.5, 0)
		launch(bot, def, if def.projectile and def.projectile.explosion then feet else aimPos, errorDeg)
		bot.mag -= 1
		local chargeTime = if def.fire.mode == "Charge" then def.fire.chargeTime or 0 else 0
		bot.nextShot = now + WeaponRegistry.fireInterval(def) + chargeTime + cfg.BurstPause * math.random()
		if bot.mag <= 0 then
			bot.reloadingUntil = now + def.ammo.reloadTime
			bot.mag = def.ammo.magazine
			bot.model:SetAttribute("Reloading", true)
		end
		return
	end
	local aim = (aimPos - origin).Unit
	local dirs = Ballistics.pelletDirections(aim, spread, def.damage.pellets, math.random(1, 2 ^ 30))
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { bot.model, CombatUtil.folder("CombatFx") }

	local DamageService = Loader.get("DamageService")
	local StatusService = Loader.get("StatusService")
	local endpoints = table.create(#dirs)
	local damageByVictim: { [Model]: { amount: number, zone: string, pos: Vector3 } } = {}
	for i, dir in dirs do
		local result = Workspace:Raycast(origin, dir * def.damage.maxRange, params)
		endpoints[i] = if result then result.Position else origin + dir * math.min(def.damage.maxRange, 600)
		if result then
			local victim = Ballistics.characterFromPart(result.Instance)
			if victim and CombatUtil.canDamage(bot.team, victim) then
				local zone = Ballistics.zoneForPart(result.Instance :: BasePart)
				local mult = if zone == "Head" then def.damage.head elseif zone == "Limb" then def.damage.limb else 1
				local amount = WeaponRegistry.damageAt(def, (result.Position - origin).Magnitude)
					* mult
					* cfg.DamageMultiplier
					* bot.tier.Damage
				local entry = damageByVictim[victim]
				if entry then
					entry.amount += amount
				else
					damageByVictim[victim] = { amount = amount, zone = zone, pos = result.Position }
				end
			elseif not victim then
				Loader.get("ProjectileService"):DamageObject(
					result.Instance,
					WeaponRegistry.damageAt(def, (result.Position - origin).Magnitude),
					bot.team
				)
			end
		end
	end
	for victim, entry in damageByVictim do
		local _, killed = DamageService:ApplyDamage({
			attacker = nil,
			attackerModel = bot.model,
			victim = victim,
			amount = entry.amount,
			weaponId = def.id,
			zone = entry.zone,
			source = "Bullet",
			position = entry.pos,
		})
		if not killed and def.statusOnHit then
			StatusService:Apply(
				victim,
				def.statusOnHit.kind,
				def.statusOnHit.duration,
				def.statusOnHit.stacks,
				nil,
				def.id
			)
		end
	end
	shotFxRemote:FireAllClients(bot.model, def.id, origin, endpoints)

	bot.mag -= 1
	bot.burstLeft -= 1
	local interval = WeaponRegistry.fireInterval(def)
	if bot.mag <= 0 then
		bot.reloadingUntil = now + def.ammo.reloadTime * (if def.ammo.shellReload then def.ammo.magazine else 1)
		bot.mag = def.ammo.magazine
		bot.model:SetAttribute("Reloading", true)
		bot.burstLeft = 0
	end
	if bot.burstLeft <= 0 then
		bot.burstLeft = math.random(cfg.BurstMin, cfg.BurstMax)
		bot.nextShot = now + interval + cfg.BurstPause * (0.6 + math.random() * 0.8)
	else
		bot.nextShot = now + interval
	end
end

-- ===== movement =====

local function followPath(bot: Bot, goal: Vector3, now: number)
	if now >= bot.nextPath and not bot.pathing then
		bot.nextPath = now + 3
		bot.pathing = true
		-- ComputeAsync yields: run it off the think loop
		task.spawn(function()
			local path = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true })
			local ok = pcall(function()
				path:ComputeAsync(bot.root.Position, goal)
			end)
			bot.pathing = false
			if ok and path.Status == Enum.PathStatus.Success then
				bot.waypoints = path:GetWaypoints()
				bot.waypointIndex = 2
			else
				bot.waypoints = {}
				if bot.humanoid.Health > 0 then
					bot.humanoid:MoveTo(goal)
				end
			end
		end)
	end
	local wp = bot.waypoints[bot.waypointIndex]
	if wp then
		if (wp.Position - bot.root.Position).Magnitude < 4 then
			bot.waypointIndex += 1
			wp = bot.waypoints[bot.waypointIndex]
		end
		if wp then
			if wp.Action == Enum.PathWaypointAction.Jump then
				bot.humanoid.Jump = true
			end
			bot.humanoid:MoveTo(wp.Position)
		end
	end
end

local function face(bot: Bot, position: Vector3)
	local flat = Vector3.new(position.X, bot.root.Position.Y, position.Z)
	if (flat - bot.root.Position).Magnitude > 0.5 then
		bot.root.CFrame = CFrame.lookAt(bot.root.Position, flat)
	end
end

-- Class ability / faction ultimate while fighting (effects run in AbilityService /
-- UltimateService; the timers here are the bots' only cooldowns).
local function useAbilities(bot: Bot, distance: number, now: number)
	local cfg = CombatConfig.Bots
	if bot.ability and now >= bot.nextAbility then
		local def = Abilities[bot.ability]
		local hurt = bot.humanoid.Health / math.max(1, bot.humanoid.MaxHealth) < cfg.AbilityHealBelow
		if def and (def.kind ~= "SelfHeal" or hurt) then
			local ok, AbilityService = pcall(Loader.get, "AbilityService")
			if ok and AbilityService and AbilityService:UseForBot(bot.model, bot.team, bot.ability, bot.className) then
				bot.nextAbility = now + def.cooldown * cfg.AbilityCooldownScale
			else
				bot.nextAbility = now + 2
			end
		end
	end
	if now >= bot.nextUltimate and distance <= cfg.UltimateRange then
		local ok, UltimateService = pcall(Loader.get, "UltimateService")
		if ok and UltimateService and UltimateService:UseForBot(bot.model, bot.team) then
			bot.nextUltimate = now + cfg.UltimateDelay * (0.7 + math.random() * 0.6)
		end
	end
end

local function think(bot: Bot, now: number)
	local cfg = CombatConfig.Bots
	if bot.target and (not CombatUtil.isAlive(bot.target) or not canSee(bot, bot.target)) then
		bot.target = nil
	end
	if not bot.target then
		local t = findTarget(bot)
		if t then
			bot.target = t
			bot.targetSince = now
		end
	end
	if now >= bot.reloadingUntil and bot.model:GetAttribute("Reloading") then
		bot.model:SetAttribute("Reloading", false)
	end

	local target = bot.target
	if not target then
		bot.humanoid.AutoRotate = true
		local goal = goals[bot.team]
		if goal then
			followPath(bot, goal, now)
		end
		return
	end

	-- fight
	bot.humanoid.AutoRotate = false
	local troot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not troot then
		return
	end
	face(bot, troot.Position)
	local distance = (troot.Position - bot.root.Position).Magnitude
	local near, far = preferredRange(bot.def)
	if now >= bot.nextStrafe then
		bot.nextStrafe = now + 0.8 + math.random() * 1.2
		bot.strafeDir = if math.random() < 0.5 then -1 else 1
	end
	local toward = (troot.Position - bot.root.Position) * Vector3.new(1, 0, 1)
	toward = if toward.Magnitude > 0 then toward.Unit else Vector3.zero
	local right = Vector3.new(-toward.Z, 0, toward.X)
	local move = right * bot.strafeDir
	if distance > far then
		move += toward
	elseif distance < near then
		move -= toward
	end
	bot.humanoid:MoveTo(bot.root.Position + move * 8)

	useAbilities(bot, distance, now)

	-- point blank: quick melee instead of shooting (MeleeService owns the cooldown)
	if distance <= cfg.MeleeRange and now - bot.targetSince >= cfg.ReactionTime * bot.tier.Reaction then
		local okMelee, melee = pcall(Loader.get, "MeleeService")
		if okMelee and melee then
			local aim = troot.Position - (bot.model:FindFirstChild("Head") :: BasePart? or bot.root).Position
			if aim.Magnitude > 1e-3 and melee:Strike(bot.model, bot.team, aim.Unit, nil) then
				bot.nextShot = math.max(bot.nextShot, now + 0.45)
				return
			end
		end
	end

	if
		now - bot.targetSince >= cfg.ReactionTime * bot.tier.Reaction
		and now >= bot.nextShot
		and now >= bot.reloadingUntil
		and distance <= bot.def.damage.maxRange
	then
		if not throwGrenade(bot, target, now) then
			fire(bot, target, now)
		end
	end
end

-- ===== public API =====

function BotService:Spawn(team: string, cframe: CFrame?, className: string?, respawn: boolean?, tier: string?): Model
	counter += 1
	local model =
		Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	local def = botPrimary(team, className)
	local grenade = WeaponRegistry.get(loadoutFor(team, className).Grenade)
	local label = className or (if team == "Immune" then "Rifleman" else "Influenza")
	model.Name = `Bot_{team}_{counter}`
	model:SetAttribute("Team", team)
	model:SetAttribute("IsBot", true)
	model:SetAttribute("DisplayName", `BOT {label} {counter}`)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	local tierName = tier or defaultTiers[team] or "Regular"
	local tierStats = CombatConfig.Bots.Tiers[tierName] or CombatConfig.Bots.Tiers.Regular
	humanoid.MaxHealth = CombatConfig.MaxHealth * tierStats.Health
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = CombatConfig.Bots.WalkSpeed * def.handling.moveSpeed * tierStats.Speed
	model:SetAttribute("BotTier", tierName)
	if tierName ~= "Regular" then
		model:SetAttribute("DisplayName", `{string.upper(tierName)} {label} {counter}`)
	end
	if tierName == "Elite" or tierName == "Veteran" then
		-- tougher bots read at a glance: a team-coloured glow on the head
		local head = model:FindFirstChild("Head")
		if head then
			local light = Instance.new("PointLight")
			light.Color = if team == "Pathogen" then Color3.fromRGB(200, 255, 90) else Color3.fromRGB(120, 200, 255)
			light.Brightness = if tierName == "Elite" then 3 else 1.2
			light.Range = if tierName == "Elite" then 12 else 7
			light.Parent = head
		end
	end
	humanoid.BreakJointsOnDeath = false
	applyVisuals(model, team, label)
	local where = (cframe or spawnCFrame(team)) + Vector3.new(math.random(-6, 6), 3, math.random(-6, 6))
	model:PivotTo(where)
	attachWeapon(model, def)
	model.Parent = CombatUtil.folder("CombatNPCs")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	local now = os.clock()
	local bot: Bot = {
		model = model,
		humanoid = humanoid,
		root = root,
		team = team,
		def = def,
		mag = def.ammo.magazine,
		reloadingUntil = 0,
		nextShot = now,
		burstLeft = math.random(CombatConfig.Bots.BurstMin, CombatConfig.Bots.BurstMax),
		target = nil,
		targetSince = now,
		strafeDir = 1,
		nextStrafe = 0,
		nextPath = 0,
		waypoints = {},
		waypointIndex = 1,
		pathing = false,
		respawn = respawn == true,
		className = className,
		grenade = if grenade and grenade.kind == "Throwable" then grenade else nil,
		grenadesLeft = Loadouts.GrenadesPerLife,
		nextGrenade = now + CombatConfig.Bots.GrenadeCooldown * math.random(),
		tier = tierStats,
		tierName = tierName,
		ability = loadoutFor(team, className).Ability,
		nextAbility = now + CombatConfig.Bots.AbilityFirstDelay * (0.5 + math.random()),
		nextUltimate = now + CombatConfig.Bots.UltimateDelay * (0.7 + math.random() * 0.6),
	}
	bots[model] = bot
	humanoid.Died:Once(function()
		bots[model] = nil
		local lastId = model:GetAttribute("LastAttacker")
		BotService.BotKilled:Fire(model, if type(lastId) == "number" then Players:GetPlayerByUserId(lastId) else nil)
		task.delay(CombatConfig.Bots.CorpseTime, function()
			model:Destroy()
		end)
		if bot.respawn then
			task.delay(CombatConfig.Bots.RespawnTime, function()
				BotService:Spawn(team, nil, className, true, tierName)
			end)
		end
	end)
	return model
end

function BotService:DespawnAll(team: string?)
	for model, bot in bots do
		if team == nil or bot.team == team then
			bot.respawn = false
			bots[model] = nil
			model:Destroy()
		end
	end
end

function BotService:SetDefaultTier(team: string, tier: string?)
	defaultTiers[team] = tier
end

function BotService:SetGoal(team: string, position: Vector3?)
	goals[team] = position
end

function BotService:Count(team: string?): number
	local n = 0
	for _, bot in bots do
		if team == nil or bot.team == team then
			n += 1
		end
	end
	return n
end

function BotService:Init()
	shotFxRemote = Remotes.unreliable(Remotes.Names.ShotFx)
end

function BotService:Start()
	local cfg = CombatConfig.Bots
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		-- think at TickRate; shooting cadence is handled by nextShot, so check every frame-ish
		if acc < 1 / cfg.TickRate then
			return
		end
		acc = 0
		local now = os.clock()
		for model, bot in bots do
			if not model.Parent or bot.humanoid.Health <= 0 then
				bots[model] = nil
				continue
			end
			local ok, err = pcall(function()
				think(bot, now)
			end)
			if not ok then
				warn(`[BotService] {model.Name}: {err}`)
			end
		end
	end)

	-- Studio convenience: put a few bots on the team opposite the first player.
	local fill = cfg.FillInStudio
	if fill > 0 and RunService:IsStudio() then
		task.wait(4)
		local first = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
		local deadline = os.clock() + 10
		while first:GetAttribute("Team") == nil and os.clock() < deadline do
			task.wait(0.5)
		end
		local enemy = if first:GetAttribute("Team") == "Pathogen" then "Immune" else "Pathogen"
		for i = 1, fill do
			local className: string? = nil
			if enemy == "Pathogen" then
				className = ({ "Influenza", "Swarm", "Bacterium" })[(i - 1) % 3 + 1]
			else
				className = ({ "Rifleman", "Neutrophil", "Macrophage" })[(i - 1) % 3 + 1]
			end
			BotService:Spawn(enemy, nil, className, true)
		end
		-- head for the player's side of the map so the fight comes to you
		local playerTeam = if enemy == "Pathogen" then "Immune" else "Pathogen"
		BotService:SetGoal(enemy, spawnCFrame(playerTeam).Position)
	end
end

return BotService
