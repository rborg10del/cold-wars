--!strict
--[[
	WeaponService (ModuleScript, ServerScriptService.Server.Combat.WeaponService)
	Auto-loaded. Server authority for every weapon: loadouts, ammo, reloads, equip
	timing, fire-rate, and hit/projectile validation. Clients only send intent.

	Remotes handled:
		WeaponAction (C->S)  ("equip", slot) | ("reload") | ("aim", bool) | ("charge") | ("cancel")
		WeaponFire   (C->S)  { id, seq, origin, aim, spread, seed, hits = { {i, part, pos} } }
		WeaponThrow  (C->S)  (origin, aim)
	Remotes sent:
		WeaponState  (S->C)  inventory snapshot after every authoritative change
		ShotFx       (S->others, unreliable) tracer endpoints for cosmetic replication
		CombatFeedback "reject" (S->C) when a shot is refused (client resyncs ammo)

	Public API (other services):
		WeaponService:SetLoadout(player, loadout) -> (ok, err)      -- validated against faction
		WeaponService:GetLoadout(player) -> Loadout
		WeaponService:GetEquipped(player) -> WeaponDef?
		WeaponService:GetMoveSpeedMultiplier(player) -> number    -- weapon + ADS + status slows
		WeaponService:RefillAmmo(player)                          -- e.g. resupply pickups
		WeaponService.ShotFired: Signal(player, def)

	Character attributes written: EquippedWeapon (id), Aiming (bool), WeaponSpeedMultiplier (number).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Signal = require(Shared.Util.Signal)
local Loader = require(Shared.Util.Loader)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local WeaponTypes = require(Shared.Weapons.WeaponTypes)
local Ballistics = require(Shared.Weapons.Ballistics)
local WeaponSkins = require(Shared.Weapons.WeaponSkins)
local Loadouts = require(Shared.Weapons.Loadouts)
local Unlocks = require(Shared.Weapons.Unlocks)
local ModelBuilder = require(Shared.Weapons.ModelBuilder)

local CombatUtil = require(script.Parent.CombatUtil)
local CharacterVisuals = require(script.Parent.Parent.Characters.CharacterVisuals)
local HitValidation = require(script.Parent.HitValidation)

type WeaponDef = WeaponTypes.WeaponDef

local WeaponService = {
	Priority = 50,
	ShotFired = Signal.new(),
}

type WeaponState = {
	def: WeaponDef,
	mag: number,
	reserve: number,
	nextShot: number,
	burstStart: number,
	burstShots: number,
	reloading: boolean,
	reloadToken: number,
	reloadEnd: number,
	chargeStart: number?,
}

type PlayerState = {
	faction: string,
	loadout: Loadouts.Loadout,
	weapons: { [string]: WeaponState },
	equipped: string,
	equipReadyAt: number,
	grenades: number,
	nextThrow: number,
	aiming: boolean,
	aimSince: number,
	lastSeq: number,
	rejects: number,
	rejectWindow: number,
	character: Model?,
}

local states: { [Player]: PlayerState } = {}
local chosenLoadouts: { [Player]: Loadouts.Loadout } = {}

local stateRemote: RemoteEvent
local shotFxRemote: UnreliableRemoteEvent
local feedbackRemote: RemoteEvent

local allowFire = CombatUtil.rateLimiter(CombatConfig.RateLimits.Fire.rate, CombatConfig.RateLimits.Fire.burst)
local allowAction =
	CombatUtil.rateLimiter(CombatConfig.RateLimits.Equip.rate * 2, CombatConfig.RateLimits.Equip.burst * 2)
local allowThrow = CombatUtil.rateLimiter(CombatConfig.RateLimits.Throw.rate, CombatConfig.RateLimits.Throw.burst)

local GUN_SLOTS = { Primary = true, Secondary = true }

-- ===== helpers =====

local function faction(player: Player): string
	local team = player:GetAttribute("Team")
	return if team == "Pathogen" then "Pathogen" else "Immune"
end

local function validLoadout(fac: string, loadout: any): (boolean, string?)
	if type(loadout) ~= "table" then
		return false, "not a table"
	end
	for _, slot in { "Primary", "Secondary", "Grenade" } do
		local def = WeaponRegistry.get(loadout[slot])
		if not def then
			return false, `unknown {slot} '{loadout[slot]}'`
		end
		if def.faction ~= fac then
			return false, `{def.id} belongs to {def.faction}`
		end
		if def.slot ~= slot then
			return false, `{def.id} is a {def.slot}, not {slot}`
		end
	end
	return true, nil
end

local function newWeaponState(def: WeaponDef): WeaponState
	return {
		def = def,
		mag = def.ammo.magazine,
		reserve = def.ammo.reserve,
		nextShot = 0,
		burstStart = -math.huge,
		burstShots = 0,
		reloading = false,
		reloadToken = 0,
		reloadEnd = 0,
		chargeStart = nil,
	}
end

local function snapshot(state: PlayerState): any
	local weapons = {}
	for slot, w in state.weapons do
		weapons[slot] = { id = w.def.id, mag = w.mag, reserve = w.reserve, reloading = w.reloading }
	end
	return {
		equipped = state.equipped,
		weapons = weapons,
		grenadeId = state.loadout.Grenade,
		grenades = state.grenades,
		ability = state.loadout.Ability,
		faction = state.faction,
	}
end

local function sync(player: Player)
	local state = states[player]
	if state then
		stateRemote:FireClient(player, snapshot(state))
	end
end

local function reject(player: Player, reason: string)
	local state = states[player]
	if state then
		local now = os.clock()
		if now - state.rejectWindow > 10 then
			state.rejectWindow = now
			state.rejects = 0
		end
		state.rejects += 1
		if state.rejects == CombatConfig.Validation.SuspicionThreshold then
			warn(`[WeaponService] {player.Name} exceeded {state.rejects} rejected shots in 10 s (last: {reason})`)
		end
	end
	feedbackRemote:FireClient(player, "reject", { reason = reason })
end

local function updateSpeedAttribute(player: Player)
	local character = player.Character
	if character then
		character:SetAttribute("WeaponSpeedMultiplier", WeaponService:GetMoveSpeedMultiplier(player))
	end
end

-- Third-person weapon model held in front of the chest (follows the torso's aim pitch).
local function attachWorldModel(player: Player, def: WeaponDef)
	local character = player.Character
	if not character then
		return
	end
	local old = character:FindFirstChild("WeaponWorldModel")
	if old then
		old:Destroy()
	end
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not torso then
		return
	end
	local skinId = player:GetAttribute(WeaponSkins.attribute(def.id))
	local model = ModelBuilder.build(def, 0.9, if type(skinId) == "string" then skinId else nil)
	model.Name = "WeaponWorldModel"
	local handle = model.PrimaryPart :: BasePart
	local offset = if def.slot == "Secondary" then CFrame.new(0.55, 0.1, -1.0) else CFrame.new(0.5, 0.15, -0.8)
	model:PivotTo(torso.CFrame * offset)
	local weld = Instance.new("Weld")
	weld.Part0 = torso
	weld.Part1 = handle
	weld.C0 = offset
	weld.Parent = handle
	model.Parent = character
	character:SetAttribute("EquippedWeapon", def.id)
end

local function cancelReload(w: WeaponState, character: Model?)
	w.reloading = false
	w.reloadToken += 1
	if character then
		character:SetAttribute("Reloading", false)
	end
end

local function startReload(player: Player, state: PlayerState, w: WeaponState)
	if w.reloading or w.mag >= w.def.ammo.magazine or w.reserve <= 0 then
		return
	end
	w.reloading = true
	w.chargeStart = nil
	w.reloadToken += 1
	local token = w.reloadToken
	local ammo = w.def.ammo
	if state.character then
		state.character:SetAttribute("Reloading", true) -- third-person reload gesture
	end
	sync(player)

	task.spawn(function()
		if ammo.shellReload then
			while w.reloading and w.reloadToken == token and w.mag < ammo.magazine and w.reserve > 0 do
				task.wait(ammo.shellReload)
				if not (w.reloading and w.reloadToken == token) or states[player] ~= state then
					return
				end
				w.mag += 1
				w.reserve -= 1
				sync(player)
			end
		else
			local duration = if w.mag == 0 then ammo.emptyReloadTime or ammo.reloadTime else ammo.reloadTime
			w.reloadEnd = os.clock() + duration
			task.wait(duration)
			if not (w.reloading and w.reloadToken == token) or states[player] ~= state then
				return
			end
			local need = ammo.magazine - w.mag
			local take = math.min(need, w.reserve)
			w.mag += take
			w.reserve -= take
		end
		if w.reloadToken == token then
			w.reloading = false
			if state.character then
				state.character:SetAttribute("Reloading", false)
			end
			sync(player)
		end
	end)
end

local function setupPlayer(player: Player, character: Model)
	local fac = faction(player)
	local className = player:GetAttribute("Class")
	character:SetAttribute("PathogenType", if type(className) == "string" then Loadouts.ClassTags[className] else nil)
	local loadout = chosenLoadouts[player]
	if not loadout or not validLoadout(fac, loadout) then
		loadout = Loadouts.Default[fac]
	end
	local state: PlayerState = {
		faction = fac,
		loadout = loadout,
		weapons = {
			Primary = newWeaponState(WeaponRegistry.require(loadout.Primary)),
			Secondary = newWeaponState(WeaponRegistry.require(loadout.Secondary)),
		},
		equipped = "Primary",
		equipReadyAt = os.clock() + 0.3,
		grenades = Loadouts.GrenadesPerLife,
		nextThrow = 0,
		aiming = false,
		aimSince = 0,
		lastSeq = -1,
		rejects = 0,
		rejectWindow = os.clock(),
		character = character,
	}
	states[player] = state
	character:SetAttribute("Aiming", false)
	-- Re-publish the speed multiplier whenever a status slow changes (connection dies with the character).
	character:GetAttributeChangedSignal("StatusSpeedMultiplier"):Connect(function()
		updateSpeedAttribute(player)
	end)
	attachWorldModel(player, state.weapons.Primary.def)
	updateSpeedAttribute(player)
	sync(player)
end

-- ===== public API =====

function WeaponService:SetLoadout(player: Player, loadout: Loadouts.Loadout): (boolean, string?)
	local ok, err = validLoadout(faction(player), loadout)
	if not ok then
		return false, err
	end
	chosenLoadouts[player] = table.clone(loadout)
	return true, nil
end

function WeaponService:GetLoadout(player: Player): Loadouts.Loadout
	local state = states[player]
	return if state then state.loadout else Loadouts.Default[faction(player)]
end

function WeaponService:GetEquipped(player: Player): WeaponDef?
	local state = states[player]
	if not state then
		return nil
	end
	local w = state.weapons[state.equipped]
	return if w then w.def else nil
end

function WeaponService:GetMoveSpeedMultiplier(player: Player): number
	local state = states[player]
	local mult = 1
	if state then
		local w = state.weapons[state.equipped]
		if w then
			mult = if state.aiming then w.def.handling.adsMoveSpeed else w.def.handling.moveSpeed
		end
	end
	local character = player.Character
	local status = if character then character:GetAttribute("StatusSpeedMultiplier") else nil
	if type(status) == "number" then
		mult *= status
	end
	return mult
end

-- Rebuilds the third-person weapon model if `weaponId` is in hand (after a skin change).
function WeaponService:RefreshWorldModel(player: Player, weaponId: string)
	local equipped = self:GetEquipped(player)
	if equipped and equipped.id == weaponId and player.Character then
		attachWorldModel(player, equipped)
	end
end

-- Full refill (stations), or with `fraction` add that share of each max reserve (drops; no grenades).
-- Returns false when nothing was missing.
function WeaponService:RefillAmmo(player: Player, fraction: number?): boolean
	local state = states[player]
	if not state then
		return false
	end
	local changed = false
	for _, w in state.weapons do
		local target = if fraction
			then math.min(w.def.ammo.reserve, w.reserve + math.ceil(w.def.ammo.reserve * fraction))
			else w.def.ammo.reserve
		if target > w.reserve then
			w.reserve = target
			changed = true
		end
	end
	if not fraction and state.grenades < Loadouts.GrenadesPerLife then
		state.grenades = Loadouts.GrenadesPerLife
		changed = true
	end
	if changed then
		sync(player)
	end
	return changed
end

-- ===== remote handlers =====

local function onAction(player: Player, action: any, arg: any)
	if not allowAction(player) then
		return
	end
	local state = states[player]
	local character = player.Character
	if not state or not character or state.character ~= character or not CombatUtil.isAlive(character) then
		return
	end
	local w = state.weapons[state.equipped]

	if action == "equip" then
		if type(arg) ~= "string" or not GUN_SLOTS[arg] or arg == state.equipped then
			return
		end
		if w then
			cancelReload(w, player.Character)
			w.chargeStart = nil
		end
		state.equipped = arg
		local nw = state.weapons[arg]
		state.equipReadyAt = os.clock() + nw.def.handling.equipTime * 0.8
		state.aiming = false
		character:SetAttribute("Aiming", false)
		attachWorldModel(player, nw.def)
		updateSpeedAttribute(player)
		sync(player)
	elseif action == "reload" then
		if w then
			startReload(player, state, w)
		end
	elseif action == "aim" then
		local aiming = arg == true
		if aiming ~= state.aiming then
			state.aiming = aiming
			state.aimSince = os.clock()
			character:SetAttribute("Aiming", aiming)
			updateSpeedAttribute(player)
		end
	elseif action == "charge" then
		if w and w.def.fire.mode == "Charge" and not w.reloading and w.mag > 0 then
			w.chargeStart = os.clock()
			character:SetAttribute("Charging", true)
		end
	elseif action == "cancel" then
		if w then
			w.chargeStart = nil
			character:SetAttribute("Charging", false)
			if w.reloading and w.def.ammo.shellReload then
				cancelReload(w, player.Character)
				sync(player)
			end
		end
	end
end

-- Server-side spread floor: a client may not claim tighter spread than physically possible.
local function minimumSpread(state: PlayerState, def: WeaponDef): number
	local aimedLongEnough = state.aiming and os.clock() - state.aimSince >= def.handling.adsTime * 0.5
	local base = if aimedLongEnough then def.spread.ads else def.spread.hip
	local bestStance = math.huge
	for _, m in CombatConfig.MovementSpread :: { [string]: number } do
		bestStance = math.min(bestStance, m)
	end
	return base * bestStance
end

local function maximumSpread(def: WeaponDef): number
	return (math.max(def.spread.max, def.spread.hip) + def.spread.moving) * CombatConfig.MovementSpread.Airborne + 2
end

local meleeService: any = nil
local function meleeLocked(player: Player): boolean
	if meleeService == nil then
		local ok, melee = pcall(Loader.get, "MeleeService")
		meleeService = if ok and melee then melee else false
	end
	return meleeService ~= false and meleeService:IsLocked(player)
end

-- Validates timing/ammo for one round. Returns the weapon state or nil (already rejected).
local function consumeRound(player: Player, state: PlayerState, payload: any): WeaponState?
	local w = state.weapons[state.equipped]
	if not w or payload.id ~= w.def.id then
		reject(player, "wrong weapon")
		sync(player)
		return nil
	end
	local now = os.clock()
	local def = w.def
	if now < state.equipReadyAt then
		reject(player, "equipping")
		return nil
	end
	if meleeLocked(player) then
		reject(player, "melee")
		return nil
	end
	if w.mag <= 0 then
		reject(player, "empty")
		sync(player)
		return nil
	end
	if w.reloading then
		if def.ammo.shellReload then
			cancelReload(w, player.Character) -- firing interrupts a shell-by-shell reload
		else
			reject(player, "reloading")
			return nil
		end
	end

	-- Time budget: nextShot advances by one interval per round; a round may arrive early by at
	-- most min(interval, JitterTolerance) so bunched packets pass but the average rate is exact.
	local jitter = CombatConfig.Validation.JitterTolerance
	local interval = WeaponRegistry.fireInterval(def)
	if def.fire.mode == "Burst" then
		local burstInterval = WeaponRegistry.burstInterval(def)
		if now - w.burstStart >= interval - math.min(interval, jitter) then
			w.burstStart = now
			w.burstShots = 1
			w.nextShot = math.max(w.nextShot, now) + burstInterval
		elseif w.burstShots < (def.fire.burstCount or 3) and w.nextShot - now <= math.min(burstInterval, jitter) then
			w.burstShots += 1
			w.nextShot = math.max(w.nextShot, now) + burstInterval
		else
			reject(player, "burst rate")
			return nil
		end
	else
		if w.nextShot - now > math.min(interval, jitter) then
			reject(player, "fire rate")
			return nil
		end
		w.nextShot = math.max(w.nextShot, now) + interval
	end

	if def.fire.mode == "Charge" then
		local need = (def.fire.chargeTime or 0) * (def.fire.minCharge or 1) - 0.15
		if not w.chargeStart or now - w.chargeStart < need then
			reject(player, "not charged")
			return nil
		end
		w.chargeStart = nil
		if player.Character then
			player.Character:SetAttribute("Charging", false)
		end
	end

	w.mag -= 1
	return w
end

local function endSpawnProtection(player: Player)
	local ok, CharacterService = pcall(Loader.get, "CharacterService")
	if ok and CharacterService and CharacterService.EndSpawnProtection then
		CharacterService:EndSpawnProtection(player)
	end
end

-- One broadcast per shot; the shooter's client ignores its own (it already drew them).
local function broadcastShot(shooter: Player, weaponId: string, origin: Vector3, endpoints: { Vector3 })
	shotFxRemote:FireAllClients(shooter, weaponId, origin, endpoints)
end

-- Validates a hit claim on a non-character target (objective core, barrier, trap) and damages it.
-- Static targets: no rewind needed, just ray, range, bounds and line of sight.
local function applyObjectHit(
	player: Player,
	shooterTeam: string?,
	def: WeaponDef,
	origin: Vector3,
	dir: Vector3,
	claim: any
): boolean
	local part, pos = claim.part, claim.pos
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") or not CombatUtil.isVector3(pos) then
		return false
	end
	local kind, root = Ballistics.objectKind(part)
	if not kind or not root then
		return false
	end
	local toPos = pos - origin
	local along = toPos:Dot(dir)
	if
		along < 0
		or along > def.damage.maxRange + 5
		or (toPos - dir * along).Magnitude > CombatConfig.Validation.RayTolerance
	then
		return false
	end
	local localPoint = part.CFrame:PointToObjectSpace(pos)
	local half = part.Size * 0.5 + Vector3.one * CombatConfig.Validation.HitboxTolerance
	if math.abs(localPoint.X) > half.X or math.abs(localPoint.Y) > half.Y or math.abs(localPoint.Z) > half.Z then
		return false
	end
	local block = Workspace:Raycast(origin, dir * math.max(along - 0.5, 0), CombatUtil.worldParams({ root }))
	if block then
		return false
	end
	local amount = WeaponRegistry.damageAt(def, along)
	if kind == "Core" then
		local ok, ObjectiveService = pcall(Loader.get, "ObjectiveService")
		if ok and ObjectiveService then
			ObjectiveService:DamageCore(player, amount)
			feedbackRemote:FireClient(
				player,
				"hit",
				{ damage = math.floor(amount + 0.5), zone = "Object", killed = false, position = pos }
			)
		end
	else
		if Loader.get("ProjectileService"):DamageObject(part, amount, shooterTeam) then
			feedbackRemote:FireClient(
				player,
				"hit",
				{ damage = math.floor(amount + 0.5), zone = "Object", killed = false, position = pos }
			)
		end
	end
	return true
end

local function onFire(player: Player, payload: any)
	if not allowFire(player) then
		return
	end
	local state = states[player]
	local character = player.Character
	if not state or state.character ~= character or not character or not CombatUtil.isAlive(character) then
		return
	end
	if type(payload) ~= "table" then
		return
	end
	local origin, aim, spread, seed, seq = payload.origin, payload.aim, payload.spread, payload.seed, payload.seq
	if
		not (
			CombatUtil.isVector3(origin)
			and CombatUtil.isUnit(aim)
			and CombatUtil.isFiniteNumber(spread)
			and CombatUtil.isFiniteNumber(seed)
			and CombatUtil.isFiniteNumber(seq)
		)
	then
		reject(player, "bad payload")
		return
	end
	if seq <= state.lastSeq then
		return -- duplicate / replayed packet
	end
	state.lastSeq = seq

	local eye = CombatUtil.eyePosition(character)
	if not eye or (origin - eye).Magnitude > CombatConfig.Validation.MaxOriginOffset then
		reject(player, "origin")
		return
	end

	local w = consumeRound(player, state, payload)
	if not w then
		return
	end
	local def = w.def
	endSpawnProtection(player)
	WeaponService.ShotFired:Fire(player, def)

	-- Clamp the claimed spread into what is physically possible for this weapon.
	local tol = CombatConfig.Validation.SpreadToleranceDeg
	if spread < minimumSpread(state, def) - tol or spread > maximumSpread(def) then
		reject(player, "spread")
		spread = math.clamp(spread, minimumSpread(state, def), maximumSpread(def))
	end

	local team = player:GetAttribute("Team")
	local shooterTeam = if type(team) == "string" then team else nil

	if def.kind == "Projectile" then
		local dir = Ballistics.pelletDirections(aim, spread, 1, seed)[1]
		local ProjectileService = Loader.get("ProjectileService")
		ProjectileService:Launch(player, def, origin, dir * (def.projectile :: any).speed, seq)
		return
	end

	-- Hitscan: regenerate the exact pellet rays from the seed.
	local pellets = def.damage.pellets
	local dirs = Ballistics.pelletDirections(aim, spread, pellets, seed)
	local endpoints: { Vector3 } = table.create(pellets)
	local damageByVictim: { [Model]: { amount: number, zone: string, pos: Vector3 } } = {}
	local usedPellets: { [number]: boolean } = {}
	local history = Loader.get("PositionHistoryService")

	if type(payload.hits) == "table" and #payload.hits <= pellets then
		for _, claim in payload.hits do
			local i = if type(claim) == "table" then claim.i else nil
			if type(i) ~= "number" or i % 1 ~= 0 or i < 1 or i > pellets or usedPellets[i] then
				continue
			end
			usedPellets[i] = true
			if typeof(claim.part) == "Instance" and Ballistics.objectKind(claim.part) then
				if applyObjectHit(player, shooterTeam, def, origin, dirs[i], claim) then
					endpoints[i] = claim.pos
				end
				continue
			end
			local result, why =
				HitValidation.validate(player, shooterTeam, def.damage.maxRange, origin, dirs[i], claim, history)
			if not result then
				if why ~= "teammate" then
					reject(player, `hit: {why}`)
				end
				continue
			end
			endpoints[i] = result.position
			local zoneMult = if result.zone == "Head"
				then def.damage.head
				elseif result.zone == "Limb" then def.damage.limb
				else 1
			local amount = WeaponRegistry.damageAt(def, result.distance) * zoneMult
			if def.bonusVsTag and result.character:GetAttribute("PathogenType") == def.bonusVsTag.tag then
				amount *= def.bonusVsTag.multiplier
			end
			local entry = damageByVictim[result.character]
			if entry then
				entry.amount += amount
				if result.zone == "Head" then
					entry.zone = "Head"
				end
			else
				damageByVictim[result.character] = { amount = amount, zone = result.zone, pos = result.position }
			end
		end
	end

	local DamageService = Loader.get("DamageService")
	local StatusService = Loader.get("StatusService")
	for victim, entry in damageByVictim do
		local _, killed = DamageService:ApplyDamage({
			attacker = player,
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
				player,
				def.id
			)
		end
	end

	local okArmory, Armory = pcall(Loader.get, "ArmoryService")
	if okArmory and Armory then
		Armory:RecordShot(player, def.id, next(damageByVictim) ~= nil)
	end

	-- Tracer endpoints for misses: server raycast against the world.
	local params = CombatUtil.worldParams()
	local reach = math.min(def.damage.maxRange, 1000)
	for i = 1, pellets do
		if not endpoints[i] then
			local hit = Workspace:Raycast(origin, dirs[i] * reach, params)
			endpoints[i] = if hit then hit.Position else origin + dirs[i] * reach
		end
	end
	broadcastShot(player, def.id, origin, endpoints)
end

local function onThrow(player: Player, origin: any, aim: any)
	if not allowThrow(player) then
		return
	end
	local state = states[player]
	local character = player.Character
	if not state or state.character ~= character or not character or not CombatUtil.isAlive(character) then
		return
	end
	if not CombatUtil.isVector3(origin) or not CombatUtil.isUnit(aim) then
		return
	end
	local now = os.clock()
	if state.grenades <= 0 or now < state.nextThrow then
		reject(player, "no grenade")
		sync(player)
		return
	end
	local eye = CombatUtil.eyePosition(character)
	if not eye or (origin - eye).Magnitude > CombatConfig.Validation.MaxOriginOffset then
		reject(player, "origin")
		return
	end
	local def = WeaponRegistry.require(state.loadout.Grenade)
	state.grenades -= 1
	state.nextThrow = now + 0.8
	endSpawnProtection(player)
	local speed = (def.projectile :: any).speed :: number
	local velocity = (aim * speed) + Vector3.new(0, speed * 0.18, 0)
	Loader.get("ProjectileService"):Launch(player, def, origin, velocity, nil)
	sync(player)
end

-- Class selection: applies on next spawn, or immediately while still spawn-protected.
local allowLoadout = CombatUtil.rateLimiter(1, 3)
local function onRequestLoadout(player: Player, className: any, primary: any): (boolean, string)
	if not allowLoadout(player) then
		return false, "Too fast"
	end
	local fac = faction(player)
	local classes = Loadouts.Classes[fac]
	if type(className) ~= "string" or not classes or not classes[className] then
		return false, "Unknown class"
	end
	if not Unlocks.isUnlocked(player, fac, className) then
		return false, `Unlocks at level {Unlocks.requiredLevel(fac, className)}`
	end
	if primary ~= nil and type(primary) ~= "string" then
		return false, "Bad primary"
	end
	local loadout = Loadouts.withPrimary(fac, className, primary)
	if not loadout then
		return false, "That primary is not an option for this class"
	end
	local ok, err = WeaponService:SetLoadout(player, loadout)
	if not ok then
		return false, err or "Invalid loadout"
	end
	player:SetAttribute("Class", className)
	player:SetAttribute("ClassPrimary", loadout.Primary)
	local character = player.Character
	if character and character:GetAttribute("SpawnProtected") and CombatUtil.isAlive(character) then
		setupPlayer(player, character)
		-- the class body changes with the class (CharacterVisuals is idempotent)
		local team = player:GetAttribute("Team")
		local strain = player:GetAttribute(`Strain{team}`)
		if type(team) == "string" then
			CharacterVisuals.apply(character, team, if type(strain) == "string" then strain else nil, className)
		end
		return true, "Equipped"
	end
	return true, "Applies on next spawn"
end

-- ===== lifecycle =====

function WeaponService:Init()
	stateRemote = Remotes.event(Remotes.Names.WeaponState)
	shotFxRemote = Remotes.unreliable(Remotes.Names.ShotFx)
	feedbackRemote = Remotes.event(Remotes.Names.CombatFeedback)
	Remotes.event(Remotes.Names.WeaponAction).OnServerEvent:Connect(onAction)
	Remotes.event(Remotes.Names.WeaponFire).OnServerEvent:Connect(onFire)
	Remotes.event(Remotes.Names.WeaponThrow).OnServerEvent:Connect(onThrow)
	Remotes.func(Remotes.Names.RequestLoadout).OnServerInvoke = onRequestLoadout
end

function WeaponService:Start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			-- Wait for CharacterService to finish building the rig (team attribute, torso).
			character:WaitForChild("Humanoid", 10)
			character:WaitForChild("UpperTorso", 10)
			if player.Character == character then
				setupPlayer(player, character)
			end
		end)
		if player.Character then
			task.spawn(setupPlayer, player, player.Character)
		end
		player:GetAttributeChangedSignal("Team"):Connect(function()
			chosenLoadouts[player] = nil -- faction changed: old loadout is invalid
			player:SetAttribute("Class", nil)
			player:SetAttribute("ClassPrimary", nil)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		chosenLoadouts[player] = nil
	end)
end

return WeaponService
