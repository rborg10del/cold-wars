--[[
	Foundation smoke test (Lune, not part of the game).

	Loads the shared foundation modules from a Rojo-built place outside Roblox
	and checks contracts that would otherwise only fail in Studio:
	  * every Config module loads
	  * CharacterPose: compute() covers every joint for every stance; gait()
	    returns finite CFrames for walk/sprint/crouch/prone/air/landing
	  * AmbienceConfig.beat stays in 0..1; every stage map has ambience
	  * SettingsConfig.sanitize clamps, snaps and rejects bad types
	  * ChallengeConfig.forDay picks DailyCount distinct keys, deterministic per day
	  * Remotes: every Kinds entry names a known remote; no duplicate names
	  * GameConfig: every stage map module exists; mode rotation names known modes

	Usage:
		rojo build -o build/place.rbxl
		lune run tools/smoke/foundation.luau build/place.rbxl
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
local gameShim = setmetatable({}, {
	__index = function(_, k)
		if k == "GetService" then
			return function(_, name)
				if name == "RunService" then
					return RunServiceShim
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
		BrickColor = roblox.BrickColor,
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


local RS = game:GetService("ReplicatedStorage")
local Shared = RS.Shared
local Config = Shared.Config

for _, module in Config:GetChildren() do
	local ok, err = pcall(load, module)
	check(ok, `Config.{module.Name} failed to load: {err}`)
end

-- CharacterPose
local CharacterPose = load(Shared.Movement.CharacterPose)
local AnimationConfig = load(Config.AnimationConfig)
local function finite(cf)
	local x, y, z = cf.Position.X, cf.Position.Y, cf.Position.Z
	local lv = cf.LookVector
	for _, v in { x, y, z, lv.X, lv.Y, lv.Z } do
		if v ~= v or v == math.huge or v == -math.huge then
			return false
		end
	end
	return true
end
for _, stance in { "Stand", "Crouch", "Prone", "Slide" } do
	for _, holding in { false, true } do
		local pose = CharacterPose.compute(stance, 0.5, 0.4, holding, false, holding)
		for joint in CharacterPose.Joints do
			check(pose[joint] ~= nil and finite(pose[joint]), `compute {stance} missing/bad {joint}`)
		end
	end
end
local phase = 0
for _, case in {
	{ stance = "Stand", speed = 17, airborne = false, sprint = 0, land = 0 },
	{ stance = "Stand", speed = 26, airborne = false, sprint = 1, land = 0 },
	{ stance = "Crouch", speed = 9, airborne = false, sprint = 0, land = 0 },
	{ stance = "Prone", speed = 3.5, airborne = false, sprint = 0, land = 0 },
	{ stance = "Stand", speed = 10, airborne = true, sprint = 0, land = 0 },
	{ stance = "Stand", speed = 0, airborne = false, sprint = 0, land = 1 },
	{ stance = "Slide", speed = 30, airborne = false, sprint = 0, land = 0 },
	{ stance = "Stand", speed = 0, airborne = false, sprint = 0, land = 0, climbing = true },
} do
	for step = 1, 20 do
		phase = CharacterPose.advancePhase(phase, case.speed, 1 / 30, AnimationConfig.Procedural)
		check(phase >= 0 and phase < 2 * math.pi, "advancePhase out of range")
		local gait = CharacterPose.gait({
			stance = case.stance,
			speed = case.speed,
			phase = phase,
			airborne = case.airborne,
			verticalVelocity = -30,
			land = case.land,
			sprint = case.sprint,
			holding = step % 2 == 0,
			time = step / 30,
			climbing = case.climbing,
		}, AnimationConfig.Procedural)
		for joint, cf in gait do
			check(CharacterPose.Joints[joint] ~= nil, `gait wrote unknown joint {joint}`)
			check(finite(cf), `gait {case.stance} produced a bad CFrame on {joint}`)
		end
	end
end

-- Ambience
local AmbienceConfig = load(Config.AmbienceConfig)
for i = 0, 200 do
	local v = AmbienceConfig.beat(i / 200)
	check(v >= 0 and v <= 1, `beat({i / 200}) = {v}`)
end
local GameConfig = load(Config.GameConfig)
local maps = game:GetService("ServerScriptService").Server.Maps
for _, stage in GameConfig.Stages do
	check(maps:FindFirstChild(stage.Map) ~= nil, `stage {stage.Id} map module {stage.Map} missing`)
	check(AmbienceConfig.Maps[stage.Map] ~= nil, `no ambience for {stage.Map}`)
end
for _, mode in GameConfig.ModeRotation do
	check(mode == "Invasion" or GameConfig[mode] ~= nil, `mode {mode} has no config`)
end

-- Settings
local SettingsConfig = load(Config.SettingsConfig)
check(SettingsConfig.sanitize("FieldOfView", 500) == 100, "FOV not clamped")
check(SettingsConfig.sanitize("FieldOfView", 80.4) == 80, "FOV not snapped")
check(SettingsConfig.sanitize("FieldOfView", "80") == nil, "string accepted for slider")
check(SettingsConfig.sanitize("FieldOfView", 0 / 0) == nil, "NaN accepted")
check(SettingsConfig.sanitize("AmbientParticles", 1) == nil, "number accepted for toggle")
check(SettingsConfig.sanitize("Nope", 1) == nil, "unknown id accepted")
for _, setting in SettingsConfig.List do
	check(SettingsConfig.sanitize(setting.Id, setting.Default) == setting.Default, `default of {setting.Id} not valid`)
	check(type(SettingsConfig.display(setting, setting.Default)) == "string", `display {setting.Id}`)
end

-- Challenges
local ChallengeConfig = load(Config.ChallengeConfig)
for day = 20000, 20030 do
	local ids = ChallengeConfig.forDay(day)
	check(#ids == ChallengeConfig.DailyCount, `day {day}: {#ids} challenges`)
	local keys = {}
	for _, id in ids do
		local def = ChallengeConfig.ById[id]
		check(def ~= nil, `unknown challenge {id}`)
		check(not keys[def.Key], `day {day}: duplicate key {def.Key}`)
		keys[def.Key] = true
	end
	local again = ChallengeConfig.forDay(day)
	check(table.concat(ids, ",") == table.concat(again, ","), `day {day} not deterministic`)
end

-- Remotes
local Remotes = load(Shared.Net.Remotes)
local seen = {}
for key, name in Remotes.Names do
	check(key == name, `Remotes.Names.{key} = {name} (key and value should match)`)
	check(not seen[name], `duplicate remote {name}`)
	seen[name] = true
end
for name, kind in Remotes.Kinds do
	check(seen[name], `Remotes.Kinds.{name} is not in Names`)
	check(kind == "RemoteFunction" or kind == "UnreliableRemoteEvent" or kind == "RemoteEvent", `bad kind {kind} for {name}`)
end

if failures > 0 then
	print(`foundation smoke test: {failures} failure(s)`)
	process.exit(1)
end
print("foundation smoke test: OK")
