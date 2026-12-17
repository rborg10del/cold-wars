--!strict
--[[
	VesselHub (ModuleScript, ServerScriptService.Server.Maps.VesselHub)
	Not auto-loaded. The lobby: the Proving Grounds training course laid on the floor
	of a giant artery (GameConfig.LobbyMap).

	- Vessel wall: rings of endothelium panels arching over the 400 × 400 floor (an arc of a
	  480-stud-diameter tube whose chord is the floor), lit by glowing elastin bands.
	- Valve membranes cap both ends; a dark branch opening on each wall is labelled with
	  the invasion route (SKIN ▸ NOSE ▸ BRAIN).
	- Red blood cells and platelets stream overhead along the vessel (Flow tags, no collision).
	- A pulsing "heart valve" landmark hangs over the centre.
	The course itself (spawns, stations, signs, resupply) comes from ProvingGrounds.buildCourse.
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)
local ProvingGrounds = require(script.Parent.ProvingGrounds)

local VesselHub = {}

VesselHub.Name = "The Artery"

local PLASMA_FLOOR = Color3.fromRGB(92, 30, 40)
local ENDOTHELIUM = Color3.fromRGB(176, 70, 82)
local ENDOTHELIUM_DARK = Color3.fromRGB(120, 40, 52)
local ELASTIN = Color3.fromRGB(255, 120, 140)
local RBC = Color3.fromRGB(205, 30, 45)
local PLATELET = Color3.fromRGB(240, 200, 170)
local VALVE = Color3.fromRGB(255, 150, 160)

local HALF = 200 -- floor half size (matches the course)
local RADIUS = 240 -- vessel radius
local CENTER_Y = -math.sqrt(RADIUS * RADIUS - HALF * HALF) -- tube axis below the floor so the chord is the floor
local RING_SPACING = 40
local PANELS = 16 -- across the visible arc

local function arcPoint(angle: number, z: number, inset: number): Vector3
	local r = RADIUS - inset
	return Vector3.new(math.cos(angle) * r, CENTER_Y + math.sin(angle) * r, z)
end

local function label(parent: Instance, position: Vector3, facing: Vector3, text: string, color: Color3)
	local panel = MapKit.block(parent, "RouteSign", Vector3.new(40, 8, 0.4), CFrame.lookAt(position, position + facing), Color3.fromRGB(20, 8, 12), Enum.Material.SmoothPlastic)
	panel.CanCollide = false
	panel.CanQuery = false
	panel.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.TextScaled = true
	textLabel.Font = Enum.Font.GothamBlack
	textLabel.TextColor3 = color
	textLabel.Text = text
	textLabel.Parent = gui
	gui.Parent = panel
end

function VesselHub.build(parent: Instance)
	local rng = Random.new(4242)
	local shell = Instance.new("Folder")
	shell.Name = "Vessel"
	shell.Parent = parent
	local flow = Instance.new("Folder")
	flow.Name = "Bloodstream"
	flow.Parent = parent

	-- Floor: the vessel's lower wall, flattened into a walkable plasma bed.
	MapKit.block(shell, "Floor", Vector3.new(HALF * 2, 4, HALF * 2), CFrame.new(0, -2, 0), PLASMA_FLOOR, Enum.Material.Sand)
	-- Invisible side walls (the arc is walkable-steep near the floor).
	for _, x in { -HALF, HALF } do
		local wall = MapKit.block(shell, "Boundary", Vector3.new(2, 120, HALF * 2), CFrame.new(x, 60, 0), PLASMA_FLOOR)
		wall.Transparency = 1
	end

	-- Vessel wall: rings of panels over the arc from one floor edge to the other.
	local a0 = math.asin(-CENTER_Y / RADIUS) -- angle where the arc meets the floor
	local a1 = math.pi - a0
	local step = (a1 - a0) / PANELS
	local chord = 2 * RADIUS * math.sin(step / 2) + 2
	for z = -HALF, HALF - RING_SPACING, RING_SPACING do
		local zc = z + RING_SPACING / 2
		local bulge = 1 + 0.03 * math.sin(zc * 0.03)
		for i = 0, PANELS - 1 do
			local angle = a0 + (i + 0.5) * step
			local outward = Vector3.new(math.cos(angle), math.sin(angle), 0)
			local center = arcPoint(angle, zc, 0) * Vector3.new(bulge, 1, 1) + outward * 3
			local tangent = Vector3.new(-math.sin(angle), math.cos(angle), 0)
			local shade = rng:NextNumber(-0.1, 0.1)
			MapKit.part(shell, {
				Name = "Endothelium",
				Size = Vector3.new(chord, 6, RING_SPACING + 1),
				CFrame = CFrame.fromMatrix(center, tangent, outward),
				Color = ENDOTHELIUM:Lerp(if shade > 0 then Color3.new(1, 1, 1) else ENDOTHELIUM_DARK, math.abs(shade) * 3),
				Material = Enum.Material.Sand,
				CastShadow = false,
			})
		end
		-- Glowing elastin band between rings (pulses with the heartbeat).
		for i = 1, PANELS - 1, 2 do
			local angle = a0 + i * step
			local outward = Vector3.new(math.cos(angle), math.sin(angle), 0)
			local tangent = Vector3.new(-math.sin(angle), math.cos(angle), 0)
			local band = MapKit.part(shell, {
				Name = "Elastin",
				Size = Vector3.new(chord * 2, 1.2, 2),
				CFrame = CFrame.fromMatrix(arcPoint(angle, z, 0.5), tangent, outward),
				Color = ELASTIN,
				Material = Enum.Material.Neon,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Transparency = 0.3,
			})
			band:SetAttribute("PulseScale", 0.03)
			band:SetAttribute("PulseSync", true)
			CollectionService:AddTag(band, "Pulse")
		end
	end

	-- Valve membranes at both ends (the course's end walls are glassy valves).
	for _, z in { -HALF, HALF } do
		local valve = MapKit.part(shell, {
			Name = "Valve",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(2, RADIUS * 2, RADIUS * 2),
			CFrame = CFrame.new(0, CENTER_Y, z) * CFrame.Angles(0, math.rad(90), 0),
			Color = VALVE,
			Material = Enum.Material.Glass,
			Transparency = 0.35,
		})
		valve.CastShadow = false
		MapKit.light(valve, VALVE, 60, 1.5)
		-- Valve leaflet seams.
		for i = 0, 2 do
			local a = i / 3 * math.pi * 2 + math.pi / 2
			MapKit.tube(shell, "ValveSeam", Vector3.new(0, 40, z), Vector3.new(math.cos(a) * 140, 40 + math.sin(a) * 140, z), 2, ELASTIN, Enum.Material.Neon).CanCollide = false
		end
	end

	-- Branch openings on the walls, labelled with the invasion route.
	local branches = {
		{ angle = a0 + step * 3.5, z = -100, text = "SKIN ▸", color = Color3.fromRGB(255, 200, 180) },
		{ angle = a0 + step * 3.5, z = 100, text = "NOSE ▸", color = Color3.fromRGB(180, 255, 160) },
		{ angle = a1 - step * 3.5, z = 0, text = "BRAIN ▸", color = Color3.fromRGB(190, 170, 255) },
	}
	for _, b in branches do
		local outward = Vector3.new(math.cos(b.angle), math.sin(b.angle), 0)
		local at = arcPoint(b.angle, b.z, 1)
		local mouth = MapKit.part(shell, {
			Name = "BranchMouth",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, 50, 50),
			CFrame = CFrame.fromMatrix(at, outward, Vector3.zAxis:Cross(outward)),
			Color = Color3.fromRGB(30, 6, 10),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		local _ = mouth
		label(shell, at - outward * 4 - Vector3.new(0, 34, 0), -outward, b.text, b.color)
	end

	-- Heart valve landmark over the centre (non-colliding, pulses with the heartbeat).
	local heart = MapKit.ball(shell, "HeartBeacon", 22, Vector3.new(0, 62, 0), VALVE, Enum.Material.Neon)
	heart.CanCollide = false
	heart.CanQuery = false
	heart:SetAttribute("PulseScale", 0.12)
	heart:SetAttribute("PulseSync", true)
	CollectionService:AddTag(heart, "Pulse")
	MapKit.light(heart, VALVE, 140, 2.5)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local tip = Vector3.new(math.cos(a) * 50, 92 + math.sin(a * 2) * 6, math.sin(a) * 50)
		local chorda = MapKit.tube(shell, "Chorda", Vector3.new(0, 62, 0), tip, 1.5, ELASTIN, Enum.Material.Neon)
		chorda.CanCollide = false
		chorda.CanQuery = false
	end

	-- Bloodstream: red blood cells and platelets drifting along the vessel overhead.
	for i = 1, 36 do
		local x = rng:NextNumber(-150, 150)
		local y = rng:NextNumber(38, 88) -- the vessel apex is at y ≈ 107
		local z = rng:NextNumber(-HALF + 20, HALF - 20)
		local diameter = rng:NextNumber(9, 13)
		local cell = MapKit.part(flow, {
			Name = "RedBloodCell",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(diameter * 0.3, diameter, diameter),
			-- Cylinder axis is X; tumble it a little and point the flow (LookVector) along -Z.
			CFrame = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(x, y, z - 1))
				* CFrame.Angles(rng:NextNumber(-0.6, 0.6), rng:NextNumber(0, math.pi), 0),
			Color = RBC,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		cell:SetAttribute("FlowDistance", rng:NextNumber(120, 260))
		cell:SetAttribute("FlowSpeed", rng:NextNumber(14, 30))
		CollectionService:AddTag(cell, "Flow")
		if i % 3 == 0 then
			local platelet = MapKit.ball(flow, "Platelet", rng:NextNumber(2, 3.5), Vector3.new(x + 12, y - 6, z), PLATELET, Enum.Material.SmoothPlastic)
			platelet.CanCollide = false
			platelet.CanQuery = false
			platelet.CastShadow = false
			platelet:SetAttribute("FlowDistance", rng:NextNumber(100, 200))
			platelet:SetAttribute("FlowSpeed", rng:NextNumber(20, 36))
			CollectionService:AddTag(platelet, "Flow")
		end
	end

	local spawns = ProvingGrounds.buildCourse(parent)

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.42
	atmosphere.Color = Color3.fromRGB(150, 50, 60)
	atmosphere.Decay = Color3.fromRGB(70, 10, 20)
	atmosphere.Haze = 2
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.9
	bloom.Size = 36
	bloom.Threshold = 1.1
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Saturation = 0.15
	grade.Contrast = 0.1
	grade.TintColor = Color3.fromRGB(255, 232, 232)

	return {
		Spawns = spawns,
		Objectives = {},
		-- LobbyVoteService builds the vote pads here (open floor on the east side, facing west).
		VoteArea = CFrame.lookAt(Vector3.new(150, 0, -95), Vector3.new(0, 0, -95)),
		-- DeployService JOIN pads (east side, north of the vote pads).
		DeployArea = CFrame.lookAt(Vector3.new(160, 0, 45), Vector3.new(0, 0, 45)),
		Lighting = {
			Ambient = Color3.fromRGB(110, 50, 60),
			OutdoorAmbient = Color3.fromRGB(120, 60, 70),
			ClockTime = 0,
			Brightness = 1,
			FogEnd = 700,
			FogColor = Color3.fromRGB(80, 20, 30),
			Effects = { atmosphere, bloom, grade } :: { Instance },
		},
	}
end

return VesselHub
