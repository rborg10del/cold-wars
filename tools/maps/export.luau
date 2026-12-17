--[[
	Map exporter for the overhead diagrams in docs/MAPS.md (Lune, not part of the game).

	Builds every map from a Rojo-built place and prints JSON (parts, objectives, control
	points, spawns) to stdout.

	Usage:
		rojo build -o build/place.rbxl
		lune run tools/maps/export.luau build/place.rbxl > build/maps.json
		python3 tools/maps/render.py build/maps.json build/maps   (needs Pillow; labels in ann.json)
		then downscale/copy the PNGs into docs/maps/.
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


local serde = require("@lune/serde")
local out = {}
local maps = game:GetService("ServerScriptService").Server.Maps
for _, name in { "ProvingGrounds", "VesselHub", "SkinStage", "NostrilStage", "BrainStage" } do
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	local data = load(maps[name]).build(folder)
	local parts = {}
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			local cf = d.CFrame
			local r = cf.RightVector
			local l = cf.LookVector
			table.insert(parts, {
				n = d.Name, c = d.CanCollide, t = d.Transparency, cls = d.ClassName,
				shape = if d:IsA("Part") then tostring(d.Shape) else "",
				p = { cf.Position.X, cf.Position.Y, cf.Position.Z },
				s = { d.Size.X, d.Size.Y, d.Size.Z },
				r = { r.X, r.Y, r.Z }, l = { l.X, l.Y, l.Z },
				col = { d.Color.R, d.Color.G, d.Color.B },
			})
		end
	end
	local objs = {}
	for _, o in data.Objectives or {} do
		local pos = o.Position or o.Center
		if pos then table.insert(objs, { id = o.Id or o.Name or "?", p = { pos.X, pos.Y, pos.Z }, r = o.Radius or 20 }) end
	end
	local ctrl = {}
	for _, o in data.ControlPoints or {} do
		table.insert(ctrl, { id = o.Id, p = { o.Position.X, o.Position.Y, o.Position.Z }, r = o.Radius })
	end
	local spawns = {}
	for team, list in data.Spawns or {} do
		for _, cf in list do table.insert(spawns, { team = team, p = { cf.Position.X, cf.Position.Y, cf.Position.Z } }) end
	end
	out[name] = { parts = parts, objectives = objs, control = ctrl, spawns = spawns }
	folder:Destroy()
end
print(serde.encode("json", out))
