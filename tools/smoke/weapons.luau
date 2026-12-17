--[[
	Weapons smoke test (Lune, not part of the game).

	Loads the shared weapon modules from a Rojo-built place outside Roblox and checks
	the data contracts that would otherwise only fail in Studio:
	  * every definition loads through WeaponRegistry (its own validation runs)
	  * every class loadout points at existing weapons of the right faction/slot and a real ability
	  * every class has an unlock level; every weapon has its own VFX profile
	  * every weapon builds a part model (Handle + Muzzle/Aim attachments) with every finish
	  * seeded pellet spread is deterministic and inside the cone; damage falloff is sane

	Usage:
		rojo build -o build/place.rbxl
		lune run tools/smoke/weapons.luau build/place.rbxl
]]
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local game = roblox.deserializePlace(fs.readFile(process.args[1]))
local Instance = roblox.Instance
roblox.implementMethod("Instance", "WaitForChild", function(self, name)
	return self:FindFirstChild(name)
end)

local function makeRandom(seed)
	local state = (seed or 1) % 2147483648
	local function nxt()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
	return {
		NextNumber = function(_, a, b)
			a = a or 0
			b = b or 1
			return a + (b - a) * nxt()
		end,
		NextInteger = function(_, a, b)
			return math.floor(a + (b - a + 1) * nxt())
		end,
	}
end

local RunServiceShim = { IsStudio = function() return false end, IsServer = function() return true end }
local wiggleTags = 0
local CollectionServiceShim = {
	AddTag = function(_, _inst, tag)
		if tag == "CW_Wiggle" then
			wiggleTags += 1
		end
	end,
	HasTag = function() return false end,
	GetTagged = function() return {} end,
}
local gameShim = setmetatable({}, {
	__index = function(_, k)
		if k == "GetService" then
			return function(_, name)
				if name == "RunService" then
					return RunServiceShim
				end
				if name == "CollectionService" then
					return CollectionServiceShim
				end
				return game:GetService(name)
			end
		end
		return game[k]
	end,
})

local cache = {}
local function load(module)
	if cache[module] then
		return cache[module]
	end
	local env = setmetatable({
		script = module,
		game = gameShim,
		workspace = game:GetService("Workspace"),
		Instance = Instance,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		NumberRange = roblox.NumberRange,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		ColorSequence = roblox.ColorSequence,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
		Enum = roblox.Enum,
		Random = { new = makeRandom },
		RaycastParams = { new = function() return {} end },
		require = function(m)
			return load(m)
		end,
		typeof = typeof,
		task = task,
		warn = function(...)
			print("WARN", ...)
		end,
	}, { __index = _G })
	local fn = luau.load(module.Source, { debugName = module:GetFullName(), environment = env })
	local result = fn()
	cache[module] = result
	return result
end

local failures = 0
local function check(cond, msg)
	if not cond then
		failures += 1
		print("FAIL", msg)
	end
end

local W = game:GetService("ReplicatedStorage").Shared.Weapons
local Registry = load(W.WeaponRegistry)
local Loadouts = load(W.Loadouts)
local Abilities = load(W.Abilities)
local Unlocks = load(W.Unlocks)
local VfxProfiles = load(W.VfxProfiles)
local WeaponSkins = load(W.WeaponSkins)
local ModelBuilder = load(W.ModelBuilder)
local Ballistics = load(W.Ballistics)
local StatusEffects = load(W.StatusEffects)

-- registry
local all = Registry.all()
local byFaction = {}
for _, def in all do
	byFaction[def.faction] = (byFaction[def.faction] or 0) + 1
end
print(string.format("weapons=%d immune=%d pathogen=%d", #all, byFaction.Immune or 0, byFaction.Pathogen or 0))
check(#all >= 20, "expected at least 20 weapons")

-- loadouts
for faction, classes in Loadouts.Classes do
	for className, loadout in classes do
		local where = faction .. "." .. className
		for slot, key in { Primary = "Primary", Secondary = "Secondary", Grenade = "Grenade" } do
			local def = Registry.get(loadout[key])
			check(def ~= nil, where .. ": unknown " .. key .. " " .. tostring(loadout[key]))
			if def then
				check(def.faction == faction, where .. ": " .. def.id .. " is " .. def.faction)
				check(def.slot == slot, where .. ": " .. def.id .. " slot " .. tostring(def.slot) .. " ~= " .. slot)
			end
		end
		check(Abilities[loadout.Ability] ~= nil, where .. ": unknown ability " .. tostring(loadout.Ability))
		check((Unlocks.ClassLevels[faction] or {})[className] ~= nil, where .. ": no unlock level")
		check(Loadouts.ClassBlurbs[className] ~= nil, where .. ": no blurb")
	end
end

-- VFX profiles: explicit entry per weapon (rawget skips the default fallback)
for _, def in all do
	check(rawget(VfxProfiles, def.id) ~= nil, "no VfxProfiles entry for " .. def.id)
end

-- status effects referenced anywhere must exist
local function checkStatus(where, status)
	if type(status) == "table" and status.kind then
		check(StatusEffects[status.kind] ~= nil, where .. ": unknown status " .. tostring(status.kind))
	end
end
for _, def in all do
	checkStatus(def.id .. ".statusOnHit", def.statusOnHit)
	local p = def.projectile
	if p then
		checkStatus(def.id .. ".projectile.status", p.status)
		if p.explosion then
			checkStatus(def.id .. ".explosion.status", p.explosion.status)
		end
		if p.zone then
			checkStatus(def.id .. ".zone.status", p.zone.status)
		end
	end
end
local function scanAbility(where, t, depth)
	if depth > 4 or type(t) ~= "table" then
		return
	end
	for k, v in t do
		if k == "status" then
			checkStatus(where, v)
		elseif type(v) == "table" then
			scanAbility(where .. "." .. tostring(k), v, depth + 1)
		end
	end
end
for id, ability in Abilities do
	if type(ability) == "table" then
		scanAbility("Abilities." .. tostring(id), ability, 0)
	end
end

-- ultimates: one per faction, statuses exist
local Ultimates = load(W.Ultimates)
for _, faction in { "Immune", "Pathogen" } do
	local ult = Ultimates.forFaction(faction)
	check(ult ~= nil, "no ultimate for " .. faction)
	if ult then
		checkStatus(ult.id .. ".allyStatus", ult.allyStatus)
		checkStatus(ult.id .. ".enemyStatus", ult.enemyStatus)
		if ult.zone then
			checkStatus(ult.id .. ".zone.status", ult.zone.status)
		end
	end
end

-- quick melee: one per faction, sane numbers, CombatConfig.HitReactions present
local Melee = load(W.Melee)
for _, faction in { "Immune", "Pathogen" } do
	local m = Melee.forFaction(faction)
	check(m ~= nil, "no melee for " .. faction)
	if m then
		check(m.damage > 0 and m.backstabDamage >= m.damage, m.id .. ": damage")
		check(m.range > 0 and m.range < 12, m.id .. ": range")
		check(m.cooldown >= m.lockout, m.id .. ": lockout longer than cooldown")
	end
end
local CombatConfig = load(W.CombatConfig)
check(CombatConfig.HitReactions ~= nil and CombatConfig.HitReactions.StaggerDamage > 0, "HitReactions config")

-- models + finishes
local models = 0
for _, def in all do
	for _, skin in WeaponSkins.list(def.faction) do
		local ok, model = pcall(ModelBuilder.build, def, nil, skin.Id)
		check(ok, def.id .. "/" .. skin.Id .. " build error: " .. tostring(model))
		if ok then
			models += 1
			local handle = model:FindFirstChild("Handle")
			check(handle ~= nil, def.id .. ": no Handle")
			if handle then
				check(handle:FindFirstChild("Muzzle") ~= nil, def.id .. ": no Muzzle attachment")
				check(handle:FindFirstChild("Aim") ~= nil, def.id .. ": no Aim attachment")
			end
			model:Destroy()
		end
	end
end
print("models built:", models)

-- ballistics
-- +X on purpose: Lune 0.10's CFrame.lookAt mirrors Y/Z for most directions (Roblox does not),
-- but returns the right basis for a pure X aim.
local aim = roblox.Vector3.new(1, 0, 0)
for _, def in all do
	if def.kind == "Hitscan" then
		local a = Ballistics.pelletDirections(aim, def.spread.hip, def.damage.pellets, 12345)
		local b = Ballistics.pelletDirections(aim, def.spread.hip, def.damage.pellets, 12345)
		check(#a == def.damage.pellets, def.id .. ": pellet count")
		for i = 1, #a do
			check((a[i] - b[i]).Magnitude < 1e-6, def.id .. ": spread not deterministic")
			local angle = math.deg(math.acos(math.clamp(a[i]:Dot(aim), -1, 1)))
			check(angle <= def.spread.hip + 0.01, def.id .. string.format(": pellet %.2f deg outside %.2f", angle, def.spread.hip))
		end
		local near = Registry.damageAt(def, 1)
		local far = Registry.damageAt(def, def.damage.maxRange)
		check(near >= far, def.id .. ": damage rises with distance")
		check(far >= def.damage.base * def.damage.minMultiplier - 1e-6, def.id .. ": falloff below minimum")
	end
end

-- faction bodies: every class of both factions builds, part counts stay reasonable
local Characters = game:GetService("ServerScriptService").Server.Characters
local BodyKit = load(Characters.BodyKit)
local bodyBuilders = { Immune = load(Characters.ImmuneBodies), Pathogen = load(Characters.PathogenBodies) }
local palette = {
	Primary = roblox.Color3.fromRGB(230, 240, 250),
	Secondary = roblox.Color3.fromRGB(120, 80, 210),
	Accent = roblox.Color3.fromRGB(70, 180, 255),
}
for faction, classes in Loadouts.Classes do
	for className in classes do
		local model = Instance.new("Model")
		local torso = Instance.new("Part")
		torso.Name = "UpperTorso"
		torso.Parent = model
		local body = Instance.new("Model")
		body.Parent = model
		local kit = BodyKit.new(body, torso, roblox.CFrame.new(0, 0.9, 0))
		local ok, err = pcall(bodyBuilders[faction].build, kit, palette, className)
		check(ok, faction .. "." .. className .. " body error: " .. tostring(err))
		check(bodyBuilders[faction].Classes[className] ~= nil, faction .. "." .. className .. " has no dedicated body")
		local parts, query = 0, 0
		for _, d in body:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				if d.CanQuery or d.CanCollide then
					query += 1
				end
			end
		end
		check(query == 0, faction .. "." .. className .. ": body parts must not be queryable/collidable")
		check(parts <= 90, faction .. "." .. className .. ": " .. parts .. " parts (budget 90)")
		print(string.format("body %-9s %-11s parts=%d", faction, className, parts))
		model:Destroy()
	end
end
print("wiggle motors:", wiggleTags)

print(failures == 0 and "weapons smoke test: OK" or ("weapons smoke test: " .. failures .. " failure(s)"))
if failures > 0 then
	process.exit(1)
end
