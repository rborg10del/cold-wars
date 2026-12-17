--[[
	Map build smoke test (Lune, not part of the game).

	Builds every map module from a Rojo-built place outside Roblox and reports
	part counts, collision/touch flags, tags, spawns and objectives. Catches
	runtime errors in map code without opening Studio.

	Usage:
		rojo build -o build/place.rbxl
		lune run tools/smoke/maps.luau build/place.rbxl

	Limits: workspace:Raycast returns nil here (so surface veins are not placed),
	CollectionService and Random are shimmed. Terrain is a fake that stores written voxels
	(math.noise is a Lua value-noise stand-in, so terrain timings are pessimistic).
	Optional: `lune run tools/smoke/maps.luau place.rbxl /tmp/hm_` dumps /tmp/hm_<Map>.json with the top walkable
	surface (below y 128) of terrain stages for tools/maps/render_terrain.py.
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
	AddTag = function(_, inst, tag)
		tagged[tag] = (tagged[tag] or 0) + 1
	end,
	HasTag = function()
		return false
	end,
	GetTagged = function()
		return {}
	end,
}
local function makeRandom(seed)
	local state = seed or 1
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
local gameShim = setmetatable({}, {
	__index = function(_, k)
		if k == "GetService" then
			return function(_, name)
				if name == "CollectionService" then
					return CollectionServiceShim
				end
				return game:GetService(name)
			end
		end
		return game[k]
	end,
})
-- Fake Terrain: keeps occupancy per voxel (4-stud grid) so the stage can be checked/rendered.
local voxels = {} -- key "x,y,z" (voxel index) -> occupancy
local terrainStats = { writes = 0 }
local TerrainShim = {
	WriteVoxels = function(_, region, res, materials, occupancies)
		terrainStats.writes += 1
		local min = region.CFrame.Position - region.Size / 2
		for i, mx in occupancies do
			for j, my in mx do
				for k, occ in my do
					if occ > 0 then
						local key = string.format(
							"%d,%d,%d",
							math.floor(min.X / 4) + i - 1,
							math.floor(min.Y / 4) + j - 1,
							math.floor(min.Z / 4) + k - 1
						)
						voxels[key] = occ
					end
				end
			end
		end
	end,
	Clear = function()
		voxels = {}
	end,
	SetMaterialColor = function() end,
	GetMaterialColor = function()
		return roblox.Color3.new(1, 1, 1)
	end,
}
-- Lua value noise (stand-in for math.noise: smooth, roughly -0.5..0.5).
local function hash(x, y, z)
	local h = math.sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453
	return (h - math.floor(h)) * 2 - 1
end
local function smooth(t)
	return t * t * (3 - 2 * t)
end
local function lerp(a, b, t)
	return a + (b - a) * t
end
local function noise(x, y, z)
	y = y or 0
	z = z or 0
	local xi, yi, zi = math.floor(x), math.floor(y), math.floor(z)
	local xf, yf, zf = smooth(x - xi), smooth(y - yi), smooth(z - zi)
	local function c(a, b, d)
		return hash(xi + a, yi + b, zi + d)
	end
	return 0.5
		* lerp(
			lerp(lerp(c(0, 0, 0), c(1, 0, 0), xf), lerp(c(0, 1, 0), c(1, 1, 0), xf), yf),
			lerp(lerp(c(0, 0, 1), c(1, 0, 1), xf), lerp(c(0, 1, 1), c(1, 1, 1), xf), yf),
			zf
		)
end
local mathShim = setmetatable({ noise = noise }, { __index = math })
local taskShim = setmetatable({ wait = function() end }, { __index = task })

local workspaceShim = setmetatable({
	Raycast = function()
		return nil
	end,
	Terrain = TerrainShim,
}, {
	__index = function(_, k)
		local v = workspace[k]
		if type(v) == "function" then
			return function(_, ...)
				return v(workspace, ...)
			end
		end
		return v
	end,
})

local cache = {}
local function load(module)
	if cache[module] then
		return cache[module]
	end
	local env
	env = setmetatable({
		script = module,
		game = gameShim,
		workspace = workspaceShim,
		Instance = Instance,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		NumberRange = roblox.NumberRange,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
		Enum = roblox.Enum,
		BrickColor = roblox.BrickColor,
		RaycastParams = function() end,
		Random = { new = makeRandom },
		require = function(m)
			return load(m)
		end,
		typeof = typeof,
		task = taskShim,
		warn = print,
		math = mathShim,
		Region3 = roblox.Region3,
	}, { __index = _G })
	env.RaycastParams = {
		new = function()
			return {}
		end,
	}
	local fn = luau.load(module.Source, { debugName = module:GetFullName(), environment = env })
	local result = fn()
	cache[module] = result
	return result
end

local failed = false
local maps = game:GetService("ServerScriptService").Server.Maps
local heightmapPath = process.args[2]
for _, name in { "ProvingGrounds", "VesselHub", "SkinStage", "NoseStage", "NostrilStage", "LungStage", "BrainStage" } do
	voxels = {}
	terrainStats.writes = 0
	local t0 = os.clock()
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	tagged = {}
	local ok, data = pcall(function()
		return load(maps[name]).build(folder)
	end)
	if not ok then
		failed = true
		print(name, "ERROR", data)
	else
		local parts, collide, small, shadowSmall, touch = 0, 0, 0, 0, 0
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				if d.CanCollide then
					collide += 1
				end
				local m = math.max(d.Size.X, d.Size.Y, d.Size.Z)
				if m < 4 then
					small += 1
					if d.CastShadow then
						shadowSmall += 1
					end
				end
				if d.CanTouch then
					touch += 1
				end
			end
		end
		local tags = {}
		for k, v in tagged do
			table.insert(tags, k .. "=" .. v)
		end
		local nvox = 0
		for _ in voxels do
			nvox += 1
		end
		if nvox > 0 then
			print(
				string.format(
					"%s terrain: %d chunk writes, %d solid voxels, build %.1f s (Lua noise)",
					name,
					terrainStats.writes,
					nvox,
					os.clock() - t0
				)
			)
			if heightmapPath then
				-- Top walkable surface below y 128 per 4x4 column: scan down for the first solid voxel.
				local cols = {}
				local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
				for key, occ in voxels do
					if occ >= 0.5 then
						local x, y, z = string.match(key, "(-?%d+),(-?%d+),(-?%d+)")
						x, y, z = tonumber(x), tonumber(y), tonumber(z)
						if y * 4 < 128 then
							local ck = x .. "," .. z
							-- the floor is the highest solid voxel that has air right above it
							if
								voxels[string.format("%d,%d,%d", x, y + 1, z)] == nil
								or voxels[string.format("%d,%d,%d", x, y + 1, z)] < 0.5
							then
								if cols[ck] == nil or y > cols[ck] then
									cols[ck] = y
								end
							end
							minX = math.min(minX, x)
							maxX = math.max(maxX, x)
							minZ = math.min(minZ, z)
							maxZ = math.max(maxZ, z)
						end
					end
				end
				local out = {}
				for ck, y in cols do
					table.insert(out, ck .. "," .. (y * 4 + 4))
				end
				local markers = {}
				local function mark(kind, cf)
					local p = if typeof(cf) == "CFrame" then cf.Position else cf
					table.insert(markers, string.format('{"k":"%s","x":%.1f,"y":%.1f,"z":%.1f}', kind, p.X, p.Y, p.Z))
				end
				for team, list in data.Spawns or {} do
					for _, cf in list do
						mark("S" .. team, cf)
					end
				end
				for _, o in data.Objectives or {} do
					mark("O" .. o.Id, o.Position)
				end
				for _, d in folder:GetDescendants() do
					if d:IsA("BasePart") and d.CanCollide and d.Transparency < 1 then
						mark("P", d.CFrame.Position)
					end
				end
				fs.writeFile(
					heightmapPath .. name .. ".json",
					'{"cols":"' .. table.concat(out, ";") .. '","markers":[' .. table.concat(markers, ",") .. "]}"
				)
				print("wrote", heightmapPath .. name .. ".json")
			end
		end
		print(
			string.format(
				"%s parts=%d colliding=%d small=%d smallShadow=%d canTouch=%d tags[%s] spawnsI=%s objectives=%s",
				name,
				parts,
				collide,
				small,
				shadowSmall,
				touch,
				table.concat(tags, ","),
				tostring(data.Spawns and data.Spawns.Immune and #data.Spawns.Immune),
				tostring(data.Objectives and #data.Objectives)
			)
		)
	end
	folder:Destroy()
end
if failed then
	process.exit(1)
end
