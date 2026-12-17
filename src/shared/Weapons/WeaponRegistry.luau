--!strict
--[[
	WeaponRegistry (ModuleScript, ReplicatedStorage.Shared.Weapons.WeaponRegistry)

	Loads every WeaponDef under Shared/Weapons/Definitions (recursively), fills
	defaults, validates, and freezes them. Used by the server (authoritative
	stats) and the client (prediction, viewmodels, HUD) so both read identical
	numbers.

	API:
		WeaponRegistry.get(id) -> WeaponDef?          (nil if unknown)
		WeaponRegistry.require(id) -> WeaponDef       (errors if unknown)
		WeaponRegistry.all() -> { WeaponDef }
		WeaponRegistry.forFaction(faction, slot?) -> { WeaponDef }
		WeaponRegistry.fireInterval(def) -> seconds between shots
		WeaponRegistry.damageAt(def, distance) -> per-pellet damage before hit-zone multiplier
]]

local WeaponTypes = require(script.Parent.WeaponTypes)

type WeaponDef = WeaponTypes.WeaponDef

local WeaponRegistry = {}

local byId: { [string]: WeaponDef } = {}
local ordered: { WeaponDef } = {}

local VALID_FACTIONS = { Immune = true, Pathogen = true }
local VALID_SLOTS = { Primary = true, Secondary = true, Grenade = true }
local VALID_KINDS = { Hitscan = true, Projectile = true, Throwable = true }
local VALID_MODES = { Auto = true, Semi = true, Burst = true, Charge = true }

local function fill(t: any, defaults: { [string]: any })
	for k, v in defaults do
		if t[k] == nil then
			t[k] = v
		end
	end
end

local function deepFreeze(t: any)
	if type(t) ~= "table" or table.isfrozen(t) then
		return
	end
	for _, v in t do
		deepFreeze(v)
	end
	table.freeze(t)
end

local function normalize(def: any, source: string): WeaponDef
	local function check(cond: any, msg: string)
		if not cond then
			error(`[WeaponRegistry] {source}: {msg}`, 0)
		end
	end

	check(type(def) == "table", "definition must return a table")
	check(type(def.id) == "string", "missing id")
	check(VALID_FACTIONS[def.faction], `bad faction '{def.faction}'`)
	check(VALID_SLOTS[def.slot], `bad slot '{def.slot}'`)
	check(VALID_KINDS[def.kind], `bad kind '{def.kind}'`)
	check(type(def.fire) == "table" and VALID_MODES[def.fire.mode], "bad fire.mode")
	check(type(def.fire.rpm) == "number" and def.fire.rpm > 0, "fire.rpm must be > 0")
	check(type(def.ammo) == "table" and def.ammo.magazine > 0, "ammo.magazine must be > 0")

	fill(def, {
		displayName = def.id,
		role = "",
		description = "",
		counterplay = "",
		category = "AR",
	})
	fill(def.fire, { burstCount = 3, burstRpm = def.fire.rpm * 2, chargeTime = 0, minCharge = 1 })
	fill(def.ammo, { reserve = def.ammo.magazine * 4, reloadTime = 2, emptyReloadTime = def.ammo.reloadTime })
	def.damage = def.damage or {}
	fill(def.damage, {
		base = 0,
		head = 1.5,
		limb = 0.85,
		pellets = 1,
		falloffStart = 50,
		falloffEnd = 150,
		minMultiplier = 0.6,
		maxRange = 500,
	})
	def.spread = def.spread or {}
	fill(def.spread, { hip = 2, ads = 0.3, perShot = 0.2, max = 5, recovery = 8, moving = 1.5 })
	def.recoil = def.recoil or {}
	fill(def.recoil, { vertical = 0.8, horizontal = 0.3, adsMultiplier = 0.65, recovery = 10, kick = 0.08 })
	def.handling = def.handling or {}
	fill(def.handling, { moveSpeed = 1, adsMoveSpeed = 0.6, adsTime = 0.22, equipTime = 0.45 })
	def.ads = def.ads or {}
	fill(def.ads, { fov = 60, scoped = false, sway = 0 })
	def.visual = def.visual or {}
	fill(def.visual, {
		body = Color3.fromRGB(230, 230, 235),
		accent = Color3.fromRGB(60, 140, 255),
		glow = Color3.fromRGB(120, 200, 255),
		tracer = true,
		tracerWidth = 0.08,
	})

	if def.kind == "Hitscan" then
		check(def.damage.base > 0, "hitscan weapon needs damage.base > 0")
		check(def.damage.falloffEnd >= def.damage.falloffStart, "falloffEnd < falloffStart")
	else
		check(type(def.projectile) == "table", "projectile/throwable weapon needs a projectile spec")
		local p = def.projectile
		check(p.speed > 0, "projectile.speed must be > 0")
		fill(
			p,
			{ gravityScale = 0, radius = 0.4, lifetime = 6, bounces = 0, bounceDamping = 0.45, explodeOnImpact = true }
		)
		if p.explosion then
			fill(p.explosion, { selfDamageMultiplier = 0.5, minDamage = 0 })
		end
		if p.split then
			fill(p.split.explosion, { selfDamageMultiplier = 0.5, minDamage = 0 })
		end
	end
	if def.fire.mode == "Charge" then
		check(def.fire.chargeTime > 0, "Charge weapons need fire.chargeTime")
	end

	return def :: WeaponDef
end

local function loadFolder(folder: Instance)
	for _, child in folder:GetDescendants() do
		if child:IsA("ModuleScript") then
			local ok, result = pcall(require, child)
			if not ok then
				warn(`[WeaponRegistry] failed to load {child:GetFullName()}: {result}`)
				continue
			end
			local okNorm, def = pcall(normalize, result, child.Name)
			if not okNorm then
				warn(def)
				continue
			end
			if byId[def.id] then
				warn(`[WeaponRegistry] duplicate weapon id '{def.id}' in {child:GetFullName()}`)
				continue
			end
			deepFreeze(def)
			byId[def.id] = def
			table.insert(ordered, def)
		end
	end
	table.sort(ordered, function(a, b)
		if a.faction ~= b.faction then
			return a.faction < b.faction
		end
		if a.slot ~= b.slot then
			return a.slot < b.slot
		end
		return a.id < b.id
	end)
end

loadFolder(script.Parent:WaitForChild("Definitions"))

function WeaponRegistry.get(id: any): WeaponDef?
	if type(id) ~= "string" then
		return nil
	end
	return byId[id]
end

function WeaponRegistry.require(id: string): WeaponDef
	local def = byId[id]
	assert(def, `[WeaponRegistry] unknown weapon '{id}'`)
	return def
end

function WeaponRegistry.all(): { WeaponDef }
	return ordered
end

function WeaponRegistry.forFaction(faction: string, slot: string?): { WeaponDef }
	local list = {}
	for _, def in ordered do
		if def.faction == faction and (slot == nil or def.slot == slot) then
			table.insert(list, def)
		end
	end
	return list
end

-- Seconds between consecutive trigger pulls (or burst starts).
function WeaponRegistry.fireInterval(def: WeaponDef): number
	return 60 / def.fire.rpm
end

-- Seconds between rounds inside a burst.
function WeaponRegistry.burstInterval(def: WeaponDef): number
	return 60 / (def.fire.burstRpm or def.fire.rpm * 2)
end

-- Linear falloff between falloffStart and falloffEnd, clamped to minMultiplier.
function WeaponRegistry.damageAt(def: WeaponDef, distance: number): number
	local d = def.damage
	if distance <= d.falloffStart then
		return d.base
	end
	if distance >= d.falloffEnd then
		return d.base * d.minMultiplier
	end
	local alpha = (distance - d.falloffStart) / math.max(d.falloffEnd - d.falloffStart, 1e-3)
	return d.base * (1 - alpha * (1 - d.minMultiplier))
end

return WeaponRegistry
