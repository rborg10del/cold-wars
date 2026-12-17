--!strict
--[[
	MapService (ModuleScript, ServerScriptService.Server.Services.MapService)

	Loads maps built from code into workspace.Map and answers spawn queries.
	A map module (src/server/Maps/*) exports:
		Name: string
		build(parent: Folder) -> { Look = "<LookConfig id>"?, Spawns = { Immune = {CFrame}, Pathogen = {CFrame} },
		                            Objectives = { ... map-specific objective data ... },
		                            Lighting = { ... optional Lighting overrides ... } }

	API:
		MapService:Load(mapName)            -- destroys the current map, builds the new one
		MapService:GetCurrent(): (string, data)
		MapService:GetSpawnCFrame(team)     -- safest team spawn (farthest from enemies)
		MapService:SetSpawns(team, {CFrame}) -- move a team's spawns (forward spawns)
		MapService.MapLoaded: Signal(mapName, data)
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LookConfig = require(ReplicatedStorage.Shared.Config.LookConfig)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local Maps = script.Parent.Parent:WaitForChild("Maps")
local MapKit = require(Maps.MapKit)

local MapService = {
	Priority = 5,
	MapLoaded = Signal.new(),
}

local currentName: string? = nil
local currentData: any = nil
local mapFolder: Folder

local DEFAULT_LIGHTING = {
	Ambient = Color3.fromRGB(70, 70, 80),
	OutdoorAmbient = Color3.fromRGB(110, 110, 120),
	ClockTime = 14,
	FogEnd = 100000,
	FogColor = Color3.fromRGB(190, 200, 210),
}

local function applyLighting(overrides: { [string]: any }?)
	for key, value in DEFAULT_LIGHTING do
		(Lighting :: any)[key] = value
	end
	-- Remove effects from the previous map.
	for _, child in Lighting:GetChildren() do
		if child:GetAttribute("MapEffect") then
			child:Destroy()
		end
	end
	if overrides then
		for key, value in overrides do
			if key == "Effects" then
				for _, effect in value do
					effect:SetAttribute("MapEffect", true)
					effect.Parent = Lighting
				end
			else
				(Lighting :: any)[key] = value
			end
		end
	end
end

local DEFAULT_TERRAIN_COLORS: { [string]: Color3 } = {}

-- Art-directed stage look (Shared/Config/LookConfig): Lighting properties, post effects and
-- smooth-Terrain material colours. Runs after applyLighting so it wins over the defaults.
local function applyLook(lookId: string?)
	local terrain = workspace.Terrain
	for name, color in DEFAULT_TERRAIN_COLORS do
		terrain:SetMaterialColor((Enum.Material :: any)[name], color)
	end
	local look = LookConfig.get(lookId)
	if not look then
		return
	end
	for key, value in LookConfig.Base do
		(Lighting :: any)[key] = value
	end
	for key, value in look.Lighting do
		(Lighting :: any)[key] = value
	end
	local function effect(className: string, props: { [string]: any }?)
		if not props then
			return
		end
		local instance = Instance.new(className)
		for key, value in props do
			(instance :: any)[key] = value
		end
		instance:SetAttribute("MapEffect", true)
		instance.Name = "Look" .. className
		instance.Parent = Lighting
	end
	effect("Atmosphere", look.Atmosphere)
	effect("BloomEffect", look.Bloom)
	effect("ColorCorrectionEffect", look.Grade)
	effect("SunRaysEffect", look.SunRays)
	effect("DepthOfFieldEffect", look.DepthOfField)
	if look.TerrainColors then
		for name, color in look.TerrainColors do
			local material = (Enum.Material :: any)[name]
			if DEFAULT_TERRAIN_COLORS[name] == nil then
				DEFAULT_TERRAIN_COLORS[name] = terrain:GetMaterialColor(material)
			end
			terrain:SetMaterialColor(material, color)
		end
	end
	if look.Water then
		for key, value in look.Water do
			(terrain :: any)[key] = value
		end
	end
end

-- Glowing heartbeat veins on walkable surfaces (AmbienceConfig), decorative only.
-- Also places the out-of-bounds vista (AmbienceConfig.Vista).
local function addVeins(mapName: string)
	local ambience = AmbienceConfig.get(mapName)
	if ambience.VeinCount <= 0 and not ambience.Vista then
		return
	end
	-- Bounds of the walkable geometry (colliding parts).
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, d in mapFolder:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide then
			local position = d.CFrame.Position
			lo = lo:Min(position)
			hi = hi:Max(position)
		end
	end
	if lo.X > hi.X then
		return
	end
	local center = (lo + hi) / 2
	if ambience.Vista then
		MapKit.vista(
			mapFolder,
			center,
			(hi - lo) * 0.5,
			ambience.Vista,
			ambience.VistaColor or Color3.new(0.6, 0.4, 0.4),
			ambience.VistaAccent or Color3.new(0.4, 0.3, 0.3),
			AmbienceConfig.Vista,
			#mapName * 31
		)
	end
	if ambience.VeinCount <= 0 then
		return
	end
	local veins = Instance.new("Folder")
	veins.Name = "Veins"
	veins.Parent = mapFolder
	local half = (hi - lo) * Vector3.new(0.45, 0.5, 0.45)
	MapKit.surfaceVeins(
		veins,
		mapFolder,
		center,
		half,
		ambience.VeinCount,
		ambience.VeinColor,
		AmbienceConfig.Vein,
		#mapName * 97,
		ambience.VeinRayTop
	)
end

function MapService:Load(mapName: string)
	local module = Maps:FindFirstChild(mapName)
	assert(module and module:IsA("ModuleScript"), `[MapService] unknown map '{mapName}'`)
	local map = require(module) :: any

	mapFolder:ClearAllChildren()
	-- Terrain-built stages sculpt workspace.Terrain (Maps/TerrainKit); every load starts clean.
	workspace.Terrain:Clear()
	local data = map.build(mapFolder)
	applyLighting(data.Lighting)
	applyLook(data.Look)
	addVeins(mapName)
	mapFolder:SetAttribute("MapName", mapName)
	-- Where the stage intro flyover looks (TransitionController): first objective, else first control point.
	local first = (data.Objectives and data.Objectives[1]) or (data.ControlPoints and data.ControlPoints[1])
	mapFolder:SetAttribute("Focus", if first then first.Position else nil)

	currentName = mapName
	currentData = data
	self.MapLoaded:Fire(mapName, data)
	print(`[ColdWars] loaded map {map.Name or mapName}`)
	return data
end

function MapService:GetCurrent(): (string?, any)
	return currentName, currentData
end

-- Replace a team's spawn list (e.g. forward spawns after an objective falls).
function MapService:SetSpawns(team: string, spawns: { CFrame })
	if currentData then
		currentData.Spawns = currentData.Spawns or {}
		currentData.Spawns[team] = spawns
	end
end

function MapService:GetMapFolder(): Folder
	return mapFolder
end

function MapService:GetSpawnCFrame(team: string): CFrame
	local spawns = currentData and currentData.Spawns and currentData.Spawns[team]
	if not spawns or #spawns == 0 then
		return CFrame.new(0, 10, 0)
	end

	-- Score each spawn by distance to the nearest living enemy; pick the best,
	-- with a little randomness so players don't stack on one point.
	local enemies: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Team") ~= team then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				table.insert(enemies, root.Position)
			end
		end
	end

	local best, bestScore = spawns[1], -math.huge
	for _, cf in spawns do
		local nearest = math.huge
		for _, position in enemies do
			nearest = math.min(nearest, (position - cf.Position).Magnitude)
		end
		local score = math.min(nearest, 200) + math.random() * 25
		if score > bestScore then
			best, bestScore = cf, score
		end
	end
	return best
end

function MapService:Init()
	mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	mapFolder.Parent = workspace

	-- The Baseplate template ships its own Atmosphere/Bloom/DepthOfField/SunRays/ColorCorrection;
	-- maps provide their own, so remove these to avoid two Atmospheres fighting.
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") or child:IsA("PostEffect") then
			child:Destroy()
		end
	end

	-- Remove template parts from a default Baseplate place so nothing interferes.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local existing = workspace:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end
end

function MapService:Start()
	-- MatchService loads the lobby map; this is a fallback if it isn't present.
	task.delay(2, function()
		if not currentName then
			self:Load(GameConfig.LobbyMap)
		end
	end)
end

return MapService
