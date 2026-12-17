--[[
	Map build smoke test (Lune, not part of the game).

	Builds every map module from a Rojo-built place outside Roblox and reports
	part counts, collision/touch flags, tags, spawns and objectives. Catches
	runtime errors in map code without opening Studio.

	Usage:
		rojo build -o build/place.rbxl
		lune run tools/smoke/maps.luau build/place.rbxl

	Limits: workspace:Raycast returns nil here (so surface veins are not placed),
	CollectionService and Random are shimmed.
]]
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local game = roblox.deserializePlace(fs.readFile(process.args[1]))
local workspace = game:GetService("Workspace")
local Instance = roblox.Instance
roblox.implementMethod("Instance", "WaitForChild", function(self, name)
	return self:FindFirstChild(name)
end)

local tagged = {}
local CollectionServiceShim = {
	AddTag = function(_, inst, tag) tagged[tag] = (tagged[tag] or 0) + 1 end,
	HasTag = function() return false end,
	GetTagged = function() return {} end,
}
local function makeRandom(seed)
	local state = seed or 1
	local function nxt()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
	return {
		NextNumber = function(_, a, b) a = a or 0; b = b or 1; return a + (b - a) * nxt() end,
		NextInteger = function(_, a, b) return math.floor(a + (b - a + 1) * nxt()) end,
	}
end
local gameShim = setmetatable({}, { __index = function(_, k)
	if k == "GetService" then
		return function(_, name)
			if name == "CollectionService" then return CollectionServiceShim end
			return game:GetService(name)
		end
	end
	return game[k]
end })
local workspaceShim = setmetatable({ Raycast = function() return nil end }, { __index = function(_, k)
	local v = workspace[k]
	if type(v) == "function" then return function(_, ...) return v(workspace, ...) end end
	return v
end })

local cache = {}
local function load(module)
	if cache[module] then return cache[module] end
	local env
	env = setmetatable({
		script = module,
		game = gameShim,
		workspace = workspaceShim,
		Instance = Instance,
		Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, CFrame = roblox.CFrame, Color3 = roblox.Color3,
		NumberRange = roblox.NumberRange, NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		UDim2 = roblox.UDim2, UDim = roblox.UDim, Enum = roblox.Enum, BrickColor = roblox.BrickColor,
		RaycastParams = function() end,
		Random = { new = makeRandom },
		require = function(m) return load(m) end,
		typeof = typeof, task = task, warn = print,
	}, { __index = _G })
	env.RaycastParams = { new = function() return {} end }
	local fn = luau.load(module.Source, { debugName = module:GetFullName(), environment = env })
	local result = fn()
	cache[module] = result
	return result
end

local failed = false
local maps = game:GetService("ServerScriptService").Server.Maps
for _, name in { "ProvingGrounds", "VesselHub", "SkinStage", "NoseStage", "BrainStage" } do
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	tagged = {}
	local ok, data = pcall(function() return load(maps[name]).build(folder) end)
	if not ok then
		failed = true
		print(name, "ERROR", data)
	else
		local parts, collide, small, shadowSmall, touch = 0, 0, 0, 0, 0
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				if d.CanCollide then collide += 1 end
				local m = math.max(d.Size.X, d.Size.Y, d.Size.Z)
				if m < 4 then small += 1; if d.CastShadow then shadowSmall += 1 end end
				if d.CanTouch then touch += 1 end
			end
		end
		local tags = {}
		for k, v in tagged do table.insert(tags, k .. "=" .. v) end
		print(string.format("%s parts=%d colliding=%d small=%d smallShadow=%d canTouch=%d tags[%s] spawnsI=%s objectives=%s",
			name, parts, collide, small, shadowSmall, touch, table.concat(tags, ","),
			tostring(data.Spawns and data.Spawns.Immune and #data.Spawns.Immune), tostring(data.Objectives and #data.Objectives)))
	end
	folder:Destroy()
end
if failed then
	process.exit(1)
end
