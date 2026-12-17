--!strict
--[[
	LungStage (ModuleScript, ServerScriptService.Server.Maps.LungStage)
	Not auto-loaded. Stage 3 — THE LUNGS (final). Layout: docs/OVERHAUL_PLAN.md §7, docs/MAPS.md.

	Sculpted smooth Terrain: hollow airways with tissue walls.
	- Trachea (+Z, attackers): a wide tube with cartilage rings, flat floor at y 6.
	- Carina junction (A): the fork where the trachea splits; a shelf on the carina face is
	  defender high ground, reached by a ramped passage from the cross bronchiole or by vines.
	- Two bronchi (left/right lanes) descend into the alveolar chamber; two cross bronchioles
	  through the carina tissue link them (flank routes).
	- Alveolar chamber (−Z, defenders): a vast pale cavity, floor y −20, with clusters of
	  alveolar mounds (walkable hills up to ~+25) and capillary bridges between them. B, the
	  Alveolar Exchange, sits in a ring of mounds at the centre.
	The whole chamber breathes (client backdrop + AmbienceConfig BreathRate).
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)
local TerrainKit = require(script.Parent.TerrainKit)

local LungStage = {}
LungStage.Name = "The Lungs"

local M = Enum.Material
local CAPILLARY = Color3.fromRGB(200, 36, 56)
local OXYGEN = Color3.fromRGB(150, 220, 255)

local noise = math.noise

local Z_FRONT, Z_BACK = 560, -560
local WALL = 26 -- tissue thickness around every airway

-- Airways: { a, b, radius } (centre line endpoints). Built as a shell (radius + WALL) then carved.
local TRACHEA = { Vector3.new(0, 52, 600), Vector3.new(0, 50, 190), 56 }
local JUNCTION = { Vector3.new(0, 50, 175), 78 } -- sphere
local BRONCHI = {
	{ Vector3.new(-30, 48, 150), Vector3.new(-150, 30, -150), 48 },
	{ Vector3.new(30, 48, 150), Vector3.new(150, 30, -150), 48 },
}
local CROSS = {
	{ Vector3.new(-110, 9, 40), Vector3.new(110, 9, 40), 13 },
	{ Vector3.new(-140, 1, -70), Vector3.new(140, 1, -70), 13 },
}
local CHAMBER = { Vector3.new(0, 70, -330), Vector3.new(300, 150, 230) } -- ellipsoid

local function base(x: number, y: number, z: number): (number, Enum.Material)
	local _ = x + y + z
	return 1000, M.Air
end

local function tissue(x: number, y: number, z: number): Enum.Material
	local n = noise(x * 0.02 + 3, y * 0.02, z * 0.02)
	return if n > 0.3 then M.Glacier elseif n < -0.4 then M.CrackedLava else M.Ground
end

local function yawBox(a: Vector3, b: Vector3, width: number, top: number, depth: number): TerrainKit.Shape
	local mid = (a + b) / 2
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local yaw = math.atan2(flat.X, flat.Z)
	return TerrainKit.box(
		Vector3.new(mid.X, top - depth / 2, mid.Z),
		Vector3.new(width / 2, depth / 2, flat.Magnitude / 2),
		4,
		yaw
	)
end

local function buildTerrain(): TerrainKit.Sculpt
	local sculpt = TerrainKit.new(base)
	local function shellAdd(shape: TerrainKit.Shape)
		sculpt:add(TerrainKit.noisy(shape, 5, 0.015, 7), M.Ground, 12)
	end

	-- 1. Tissue shells around every airway.
	shellAdd(TerrainKit.capsule(TRACHEA[1], TRACHEA[2], TRACHEA[3] + WALL))
	shellAdd(TerrainKit.sphere(JUNCTION[1], JUNCTION[2] + WALL))
	for _, b in BRONCHI do
		shellAdd(TerrainKit.capsule(b[1], b[2], b[3] + WALL))
	end
	shellAdd(TerrainKit.ellipsoid(CHAMBER[1], CHAMBER[2] + Vector3.one * WALL))

	-- 2. Air inside them.
	sculpt:carve(TerrainKit.capsule(TRACHEA[1] + Vector3.new(0, 0, 80), TRACHEA[2], TRACHEA[3]), 6)
	sculpt:carve(TerrainKit.sphere(JUNCTION[1], JUNCTION[2]), 10)
	for _, b in BRONCHI do
		sculpt:carve(TerrainKit.capsule(b[1], b[2], b[3]), 8)
	end
	sculpt:carve(TerrainKit.noisy(TerrainKit.ellipsoid(CHAMBER[1], CHAMBER[2]), 10, 0.01, 2), 14)
	for _, c in CROSS do
		sculpt:carve(TerrainKit.capsule(c[1], c[2], c[3]), 4)
	end
	-- Ramped passage from the upper cross bronchiole up onto the carina shelf.
	sculpt:carve(TerrainKit.capsule(Vector3.new(0, 10, 40), Vector3.new(0, 40, 92), 10), 4)

	-- 3. Cartilage rings on the trachea and bronchi walls (paint only: no floor bumps).
	for z = 560, 210, -34 do
		sculpt:paint(
			TerrainKit.capsule(Vector3.new(0, 51, z - 5), Vector3.new(0, 51, z + 5), TRACHEA[3] + 6),
			M.Limestone
		)
	end

	-- 4. Floors: flat walkways laid in the round airways.
	sculpt:add(
		TerrainKit.slab(-48, 48, 190, 640, function()
			return 6
		end, -20, 6, 6),
		M.Mud,
		8
	)
	sculpt:add(
		TerrainKit.slab(-70, 70, 100, 240, function()
			return 4
		end, -20, 4, 10),
		M.Mud,
		10
	)
	for _, b in BRONCHI do
		local a2 = Vector3.new(b[1].X, 0, b[1].Z)
		local b2 = Vector3.new(b[2].X, 0, b[2].Z)
		-- Floor descends from 4 to −16 along the bronchus.
		local steps = 4
		for i = 0, steps - 1 do
			local p0 = a2:Lerp(b2, i / steps)
			local p1 = a2:Lerp(b2, (i + 1) / steps)
			local top = 4 - 20 * ((i + 0.5) / steps)
			sculpt:add(yawBox(p0, p1, 54, top, 24), M.Mud, 10)
		end
	end
	-- Chamber floor.
	sculpt:add(
		TerrainKit.slab(-280, 280, -520, -120, function(x, z)
			return -20 + noise(x * 0.02, z * 0.02, 9) * 2
		end, -60, -16, 20),
		M.Mud,
		14
	)

	-- 5. Carina shelf: defender high ground on the face of the fork.
	sculpt:add(
		TerrainKit.slab(-34, 34, 84, 112, function()
			return 34
		end, -10, 34, 6),
		M.Limestone,
		6
	)

	-- 6. Alveolar mounds: clusters of merged sacs (walkable hills) in the chamber.
	local clusters = {
		{ Vector3.new(-170, -20, -260), 4 },
		{ Vector3.new(170, -20, -250), 4 },
		{ Vector3.new(-90, -20, -420), 3 },
		{ Vector3.new(95, -20, -430), 3 },
		{ Vector3.new(-200, -20, -400), 3 },
		{ Vector3.new(210, -20, -390), 3 },
		{ Vector3.new(0, -20, -230), 2 },
	}
	-- Each cluster: a broad low base you can walk up (~10 tall), with sacs on top as cover.
	for ci, c in clusters do
		local centre, count = c[1], c[2]
		sculpt:add(TerrainKit.ellipsoid(centre + Vector3.new(0, -4, 0), Vector3.new(48, 14, 44)), M.Glacier, 14)
		for i = 1, count do
			local a = i / count * math.pi * 2 + ci
			local size = 9 + noise(ci, i, 0.5) * 3
			local p = centre + Vector3.new(math.cos(a) * 24, 9, math.sin(a) * 22)
			sculpt:add(TerrainKit.ellipsoid(p, Vector3.new(size, size * 0.75, size)), M.Glacier, 5)
		end
	end
	-- Ring of low sacs around B (cover with gaps).
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + 0.26
		local p = Vector3.new(math.cos(a) * 52, -24, -360 + math.sin(a) * 46)
		sculpt:add(TerrainKit.ellipsoid(p, Vector3.new(14, 10, 12)), M.Glacier, 6)
	end
	return sculpt
end

function LungStage.build(parent: Instance)
	local rng = Random.new(3303)
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = parent

	local sculpt = buildTerrain()
	local stats =
		sculpt:write(workspace.Terrain, Vector3.new(-340, -100, -600), Vector3.new(340, 260, 700), { Shell = 16 })
	print(
		`[LungStage] terrain: {stats.Written} chunks, {stats.Blocks} surface blocks, {stats.Voxels} voxels evaluated, {string.format(
			"%.2f",
			stats.Seconds
		)} s`
	)

	local function at(x: number, z: number, top: number): Vector3
		return Vector3.new(x, sculpt:groundY(x, z, top), z)
	end

	for _, z in { Z_FRONT, Z_BACK } do
		MapKit.part(
			parent,
			{ Name = "Boundary", Size = Vector3.new(800, 500, 4), CFrame = CFrame.new(0, 80, z), Transparency = 1 }
		)
	end

	-- Capillary bridges between alveolar mound tops (walkable planks + glowing vessel).
	local bridges = {
		{ Vector3.new(-170, 0, -260), Vector3.new(-90, 0, -420) },
		{ Vector3.new(170, 0, -250), Vector3.new(95, 0, -430) },
		{ Vector3.new(-90, 0, -420), Vector3.new(95, 0, -430) },
		{ Vector3.new(-200, 0, -400), Vector3.new(-170, 0, -260) },
		{ Vector3.new(210, 0, -390), Vector3.new(170, 0, -250) },
	}
	for _, b in bridges do
		local a = at(b[1].X, b[1].Z, 60)
		local c = at(b[2].X, b[2].Z, 60)
		MapKit.plank(
			props,
			"CapillaryBridge",
			a + Vector3.new(0, -0.5, 0),
			c + Vector3.new(0, -0.5, 0),
			7,
			1.6,
			Color3.fromRGB(170, 50, 66),
			M.SmoothPlastic
		)
		for _, side in { -1, 1 } do
			local offset = (c - a):Cross(Vector3.yAxis).Unit * side * 3.8
			local vessel = MapKit.tube(
				props,
				"Capillary",
				a + offset + Vector3.new(0, 0.6, 0),
				c + offset + Vector3.new(0, 0.6, 0),
				1.2,
				CAPILLARY,
				M.Neon
			)
			vessel.CanCollide = false
			vessel.CanQuery = false
			vessel.CastShadow = false
			vessel:SetAttribute("PulseScale", 0.15)
			vessel:SetAttribute("PulseSync", true)
			CollectionService:AddTag(vessel, "Pulse")
		end
	end

	-- Mucus plugs as cover in the trachea and bronchi (vault height and stop height).
	local plugs = {
		{ -20, 440, 3.8 },
		{ 24, 380, 7 },
		{ -26, 300, 3.8 },
		{ 18, 250, 7 },
		{ -80, 60, 3.8 },
		{ 85, 40, 3.8 },
		{ -120, -60, 7 },
		{ 120, -80, 7 },
	}
	for _, p in plugs do
		local pos = at(p[1], p[2], 40)
		local plug = MapKit.block(
			props,
			"MucusPlug",
			Vector3.new(14, p[3], 5),
			CFrame.new(pos + Vector3.new(0, p[3] / 2 - 0.4, 0)) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0),
			Color3.fromRGB(206, 224, 140),
			M.Glass
		)
		plug.Transparency = 0.25
		plug:SetAttribute("Surface", "Mucus")
	end

	-- Vines up the carina shelf from the junction floor.
	for _, x in { -20, 20 } do
		local foot = at(x, 116, 20)
		MapKit.climbVine(
			props,
			foot - Vector3.new(0, 1, 0),
			34 - foot.Y + 1,
			Vector3.zAxis,
			4,
			Color3.fromRGB(230, 170, 170)
		)
	end

	-- Oxygen glow along the chamber floor (light pools, no shadows).
	for i = 1, 8 do
		local p = at(rng:NextNumber(-220, 220), rng:NextNumber(-480, -160), 60) + Vector3.new(0, 2, 0)
		local orb = MapKit.ball(props, "OxygenBubble", rng:NextNumber(4, 8), p + Vector3.new(0, 4, 0), OXYGEN, M.Neon)
		orb.CanCollide = false
		orb.CanQuery = false
		orb.Transparency = 0.3
		MapKit.light(orb, OXYGEN, 30, 1)
	end

	-- B: the Alveolar Exchange.
	local coreFloor = at(0, -360, 40)
	local coreCenter = coreFloor + Vector3.new(0, 16, 0)
	local core = MapKit.ball(props, "AlveolarExchange", 26, coreCenter, OXYGEN, M.Neon)
	core:SetAttribute("PulseScale", 0.07)
	CollectionService:AddTag(core, "Pulse")
	MapKit.light(core, OXYGEN, 90, 3).Shadows = true
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local vessel = MapKit.tube(
			props,
			"ExchangeVessel",
			coreCenter,
			coreCenter + Vector3.new(math.cos(a) * 80, 110, math.sin(a) * 60),
			3.5,
			CAPILLARY,
			M.Neon
		)
		vessel.CanCollide = false
		vessel.CanQuery = false
		vessel.CastShadow = false
	end

	local function row(z: number, faceZ: number, xs: { number }, top: number): { CFrame }
		local list = {}
		for _, x in xs do
			local p = at(x, z, top) + Vector3.new(0, 1, 0)
			table.insert(list, CFrame.lookAt(p, Vector3.new(p.X, p.Y, faceZ)))
		end
		return list
	end
	local trachea = { -36, -24, -12, 0, 12, 24, 36 }
	local bronchi: { CFrame } = {}
	for _, cf in row(-20, 400, { -95, -85, -75 }, 40) do
		table.insert(bronchi, cf)
	end
	for _, cf in row(-20, 400, { 75, 85, 95 }, 40) do
		table.insert(bronchi, cf)
	end
	local chamberBack = row(-500, 0, { -60, -40, -20, 0, 20, 40, 60 }, 40)

	MapKit.resupply(props, at(30, 500, 40), "Pathogen")
	MapKit.resupply(props, at(-30, 220, 40), "Pathogen")
	MapKit.resupply(props, at(-90, -30, 40), "Immune")
	MapKit.resupply(props, at(40, -500, 40), "Immune")

	local junctionPos = at(0, 175, 40)
	local objectives: { any } = {
		{
			Id = "A",
			Name = "Carina",
			Kind = "Capture",
			Position = junctionPos,
			Radius = 34,
			Height = 34,
			SpawnsAfter = {
				Pathogen = row(330, -400, trachea, 40),
				Immune = chamberBack,
			},
		},
		{
			Id = "B",
			Name = "Alveolar Exchange",
			Kind = "Core",
			Position = coreFloor,
			Radius = 36,
			Height = 50,
			Visual = core,
		},
	}

	return {
		Look = "Lungs",
		Spawns = {
			Pathogen = row(520, 0, trachea, 40),
			Immune = bronchi,
		},
		Objectives = objectives,
		ArenaSpawns = {
			Pathogen = row(520, 0, trachea, 40),
			Immune = chamberBack,
		},
		ControlPoints = {
			{ Id = "A", Name = "Trachea", Position = at(0, 330, 40), Radius = 28 },
			{ Id = "B", Name = "Carina", Position = junctionPos, Radius = 30 },
			{ Id = "C", Name = "Alveoli", Position = at(0, -300, 40), Radius = 30 },
		},
	}
end

return LungStage
