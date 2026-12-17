--!strict
--[[
	NostrilStage (ModuleScript, ServerScriptService.Server.Maps.NostrilStage)
	Not auto-loaded. Stage 2 — THE NOSTRIL: the fight up the inside of the nasal cavity.
	Layout and reasoning: docs/OVERHAUL_PLAN.md §7, docs/MAPS.md.

	The cavity is sculpted smooth Terrain (TerrainKit): a curving tube of tissue ~330 wide and
	~260 tall that climbs 40 studs from the nostril (+Z, attackers, daylight) to the deep
	cavity (−Z, defenders, crimson haze). Parts are used only where gameplay needs exact
	shapes (vault-height cilia clumps, mucus curtains) or things glow/move.

	Height bands: floor 0 → 12 → 40, septum ledge 18, inferior turbinate ridge 30,
	septum arch bridge 44, middle turbinate walk 72–80, olfactory plateau 58.

	Routes, attackers' half (+Z):  left  = septum ledge (y 18)
	                               mid   = floor through the cilia bed
	                               right = turbinate ridge (y 30) or the channel behind it,
	                                       linked to mid by a tunnel through the ridge
	        defenders' half (−Z):  high  = septum arch → middle turbinate walk → plateau
	                               low   = meatus channel under the middle turbinate
	                               mid   = floor through the mucus curtain gaps
	                               right = wall ramp onto the plateau / tunnel under it

	Objectives: A "Mucus Gland" (bowl under the septum arch) → B "Olfactory Gateway" core
	on the bony plateau.
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)
local TerrainKit = require(script.Parent.TerrainKit)

local NostrilStage = {}
NostrilStage.Name = "The Nostril"

local M = Enum.Material
local MUCUS = Color3.fromRGB(206, 232, 110)
local CILIA = Color3.fromRGB(255, 196, 204)
local HAIR = Color3.fromRGB(54, 36, 30)
local NERVE = Color3.fromRGB(255, 214, 110)
local VESSEL = Color3.fromRGB(190, 24, 46)
local TISSUE_PART = Color3.fromRGB(176, 70, 80)

local ss = TerrainKit.smoothstep
local noise = math.noise
local sqrt, min = math.sqrt, math.min

-- Play-space limits (invisible walls); the tube keeps going beyond them as scenery.
local Z_FRONT, Z_BACK = 478, -476
-- Where the tube ends (open both ends: the backdrop shows through).
local Z_MOUTH, Z_THROAT = 560, -680

-- Floor height of the cavity centre line (before local features).
local function floorBase(z: number): number
	return 6 * ss(300, 150, z) + 6 * ss(150, -60, z) + 28 * ss(-60, -220, z)
end

-- Gentle organic floor relief + the gland bowl at A.
local GLAND = Vector2.new(0, 40)
local function floorY(x: number, z: number): number
	local y = floorBase(z)
	y += noise(x * 0.018, z * 0.018, 3.1) * 2.2 + noise(x * 0.06, z * 0.06, 7.7) * 0.6
	local dx, dz = x - GLAND.X, z - GLAND.Y
	local r2 = (dx * dx + dz * dz) / (42 * 42)
	y -= 5 * math.exp(-r2 * 1.6)
	-- Floor curls up into the walls (rounded corners instead of a flat seam).
	local edge = math.abs(x) - 120
	if edge > 0 then
		y += edge * edge * 0.012
	end
	return y
end

-- Cavity cross-section (ellipse) as a function of z: wide at the nostril, narrow at the throat.
local function tube(z: number): (number, number, number)
	local hw, hh = 165, 190
	if z > 380 then
		local t = z - 380
		hw += t * 0.9
		hh += t * 0.55
	elseif z < -470 then
		local t = -470 - z
		hw -= t * 0.4
		hh -= t * 0.4
	end
	return hw, hh, floorBase(z) + 70
end

local function base(x: number, y: number, z: number): (number, Enum.Material)
	if z > Z_MOUTH or z < Z_THROAT then
		return 1000, M.Air
	end
	local hw, hh, cy = tube(z)
	local ex, ey = x / hw, (y - cy) / hh
	local ellipse = (sqrt(ex * ex + ey * ey) - 1) * min(hw, hh)
	local fy = floorY(x, z)
	local above = y - fy
	-- Walls get big organic folds; the floor stays walkable.
	local wallness = ss(6, 30, above)
	local folds = (noise(x * 0.011, y * 0.011, z * 0.011) * 16 + noise(x * 0.035, y * 0.035, z * 0.035) * 4) * wallness
	local d = min(-ellipse + folds, above)

	-- Material: wet floor, glossy membranes, dry crust near the nostril, deep tissue overhead.
	local n = noise(x * 0.02 + 11, y * 0.02, z * 0.02)
	local mat: Enum.Material
	if above < 5 then
		if z > 360 and n > -0.1 then
			mat = M.Salt
		elseif n > 0.3 then
			mat = M.Glacier
		else
			mat = M.Mud
		end
	elseif above > 130 then
		mat = if n > 0.25 then M.Glacier else M.Slate
	elseif n > 0.32 then
		mat = M.Glacier
	elseif n < -0.42 then
		mat = M.CrackedLava
	else
		mat = M.Ground
	end
	return d, mat
end

local function flat(height: number): (number, number) -> number
	return function()
		return height
	end
end

-- Linear ramp top along z: `h0` at z0, `h1` at z1.
local function rampZ(z0: number, h0: number, z1: number, h1: number): (number, number) -> number
	return function(_, z)
		return h0 + (h1 - h0) * math.clamp((z - z0) / (z1 - z0), 0, 1)
	end
end

local function buildTerrain(): TerrainKit.Sculpt
	local sculpt = TerrainKit.new(base)

	-- 1. Septum ledge along the left wall (attackers' high lane), ramps at both ends.
	sculpt:add(TerrainKit.slab(-175, -118, 40, 340, flat(18), -10, 18, 6), M.Ground, 6)
	sculpt:add(TerrainKit.slab(-175, -126, 340, 404, rampZ(340, 18, 404, -2), -10, 18, 4), M.Ground, 6)
	sculpt:add(TerrainKit.slab(-175, -126, -24, 40, rampZ(-24, 11, 40, 18), -10, 18, 4), M.Ground, 6)

	-- 2. Inferior turbinate ridge (right): rounded tissue roll with a flat crest, ramps at both
	--    ends, and a tunnel through it at z 180 that links the floor to the hidden right channel.
	sculpt:add(
		TerrainKit.noisy(TerrainKit.capsule(Vector3.new(95, 4, 296), Vector3.new(95, 8, 64), 25, 23), 2.5, 0.05, 4),
		M.Ground,
		8
	)
	sculpt:add(TerrainKit.slab(84, 106, 64, 296, flat(30), 0, 30, 4), M.Glacier, 4)
	sculpt:add(TerrainKit.slab(86, 104, 296, 352, rampZ(296, 30, 352, 0), -6, 30, 3), M.Ground, 6)
	sculpt:add(TerrainKit.slab(86, 104, 10, 64, rampZ(10, 8, 64, 30), -6, 30, 3), M.Ground, 6)
	sculpt:carve(TerrainKit.capsule(Vector3.new(36, 13, 180), Vector3.new(156, 13, 180), 8.5), 3)

	-- 3. Septum arch: a thick tissue bridge spanning the cavity behind A (defender overhang),
	--    two tissue columns under it, wall ramps up from the defenders' side.
	sculpt:add(TerrainKit.noisy(TerrainKit.slab(-190, 190, -54, -28, flat(44), 34, 44, 6), 1.5, 0.06, 9), M.Ground, 5)
	for _, x in { -62, 62 } do
		sculpt:add(TerrainKit.capsule(Vector3.new(x, 0, -41), Vector3.new(x, 40, -41), 7, 10), M.Ground, 6)
	end
	sculpt:add(TerrainKit.slab(-170, -128, -150, -54, rampZ(-150, 23, -54, 44), -4, 44, 4), M.Ground, 6)
	sculpt:add(TerrainKit.slab(128, 170, -150, -54, rampZ(-150, 23, -54, 44), -4, 44, 4), M.Ground, 6)

	-- 4. Middle turbinate: a huge scroll of tissue hanging off the left wall. Its crest is the
	--    high walk (y 72 → 80); underneath is the low, wet meatus channel.
	sculpt:add(
		TerrainKit.noisy(TerrainKit.capsule(Vector3.new(-72, 52, -88), Vector3.new(-72, 64, -272), 20, 14), 3, 0.04, 2),
		M.Glacier,
		10
	)
	sculpt:add(TerrainKit.slab(-200, -72, -272, -88, rampZ(-88, 76, -272, 84), 62, 84, 8), M.Slate, 10)
	sculpt:add(TerrainKit.slab(-84, -58, -272, -88, rampZ(-88, 72, -272, 80), 60, 80, 5), M.Ground, 4)
	-- Ramp from the septum arch up onto the turbinate walk, and down from it to the plateau.
	sculpt:add(TerrainKit.slab(-92, -60, -88, -54, rampZ(-54, 44, -88, 72), 34, 72, 4), M.Ground, 4)
	sculpt:add(TerrainKit.slab(-96, -60, -334, -272, rampZ(-334, 58, -272, 80), 40, 80, 4), M.Ground, 4)

	-- 5. Olfactory plateau (bone): an 18-stud cliff with the core on top, a wall ramp on the
	--    right, and a rising tunnel from the cliff foot up through the plateau (flank).
	sculpt:add(
		TerrainKit.noisy(TerrainKit.slab(-150, 150, -520, -330, flat(58), 0, 58, 10), 1.2, 0.07, 5),
		M.Limestone,
		4
	)
	sculpt:add(TerrainKit.slab(118, 158, -330, -236, rampZ(-236, 40, -330, 58), 20, 58, 4), M.Limestone, 6)
	sculpt:carve(TerrainKit.capsule(Vector3.new(44, 47, -296), Vector3.new(44, 47, -388), 8), 3)
	sculpt:carve(TerrainKit.capsule(Vector3.new(44, 47, -388), Vector3.new(44, 63, -428), 8), 3)

	-- 6. Organic full-cover lumps on the floor (each ~9-13 tall: stop cover, mantle-able).
	local lumps = {
		Vector3.new(-40, 0, 330),
		Vector3.new(50, 0, 300),
		Vector3.new(-80, 0, 150),
		Vector3.new(30, 0, 120),
		Vector3.new(-62, 0, -128),
		Vector3.new(90, 0, -120),
		Vector3.new(20, 0, -230),
		Vector3.new(-20, 0, -290),
	}
	for i, p in lumps do
		local y = floorBase(p.Z)
		sculpt:add(
			TerrainKit.noisy(TerrainKit.ellipsoid(Vector3.new(p.X, y, p.Z), Vector3.new(11, 12, 8)), 1.5, 0.12, i),
			M.Ground,
			5
		)
	end
	-- Root mounds of the nasal hairs near the nostril.
	for i = 1, 14 do
		local x = -130 + (i - 1) * 20 + noise(i, 0.5, 0) * 8
		local z = 400 + noise(i, 1.5, 0) * 50
		sculpt:add(TerrainKit.ellipsoid(Vector3.new(x, floorBase(z) - 2, z), Vector3.new(9, 5, 9)), M.Salt, 5)
	end
	return sculpt
end

function NostrilStage.build(parent: Instance)
	local rng = Random.new(2302)
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = parent

	-- Terrain first: everything else is placed on it.
	local sculpt = buildTerrain()
	local stats = sculpt:write(
		workspace.Terrain,
		Vector3.new(-340, -40, Z_THROAT - 8),
		Vector3.new(340, 320, Z_MOUTH + 8),
		{ Shell = 16 }
	)
	print(
		`[NostrilStage] terrain: {stats.Written} chunks, {stats.Blocks} surface blocks, {stats.Voxels} voxels evaluated, {string.format(
			"%.2f",
			stats.Seconds
		)} s`
	)

	local function ground(x: number, z: number, top: number?): number
		return sculpt:groundY(x, z, top or (floorBase(z) + 30))
	end
	local function at(x: number, z: number, top: number?): Vector3
		return Vector3.new(x, ground(x, z, top), z)
	end

	-- Invisible play-space ends (the tube continues beyond them as scenery).
	for _, z in { Z_FRONT, Z_BACK } do
		MapKit.part(parent, {
			Name = "Boundary",
			Size = Vector3.new(700, 420, 4),
			CFrame = CFrame.new(0, 150, z),
			Transparency = 1,
		})
	end
	-- Keep players off the very top of the tube walls/turbinate scroll.
	MapKit.part(parent, {
		Name = "Ceiling",
		Size = Vector3.new(700, 4, 1000),
		CFrame = CFrame.new(0, 130, 0),
		Transparency = 1,
		CanQuery = false,
	})

	-- Daylight through the nostril: a bright membrane far out at the mouth.
	do
		local glow = MapKit.block(
			props,
			"NostrilDaylight",
			Vector3.new(560, 380, 2),
			CFrame.new(0, 150, Z_MOUTH + 120),
			Color3.fromRGB(255, 232, 212),
			M.Neon
		)
		glow.CanCollide = false
		glow.CanQuery = false
		glow.CastShadow = false
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Front
		light.Range = 60
		light.Angle = 110
		light.Brightness = 2.5
		light.Color = Color3.fromRGB(255, 226, 206)
		light.Shadows = true
		light.Parent = glow
	end

	-- 1. Nasal hair forest at the nostril: trunks lean inward (toward −Z), real cover.
	for _ = 1, 22 do
		local x = rng:NextNumber(-140, 140)
		local z = rng:NextNumber(352, 470)
		if math.abs(x) < 58 and z > 418 then
			x += if x < 0 then -60 else 60 -- keep the attackers' spawn row clear
		end
		local root = at(x, z) - Vector3.new(0, 3, 0)
		local tip = root + Vector3.new(rng:NextNumber(-30, 30), rng:NextNumber(110, 160), rng:NextNumber(-110, -50))
		local hair = MapKit.tube(
			props,
			"NasalHair",
			root,
			tip,
			rng:NextNumber(6, 10),
			HAIR:Lerp(Color3.fromRGB(90, 66, 52), rng:NextNumber()),
			M.Wood
		)
		hair:SetAttribute("Surface", "Hard")
	end

	-- 2. Cilia bed (choke 1): vault-height clumps (3.8 tall) with swaying strands on top.
	local function ciliaClump(position: Vector3)
		local mound = MapKit.part(props, {
			Name = "CiliaClump",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3.8, 9, 9),
			CFrame = CFrame.new(position + Vector3.new(0, 1.9, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = TISSUE_PART,
			Material = M.Sand,
		})
		mound:SetAttribute("Surface", "Tissue")
		for _ = 1, 9 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(0, 3.5)
			local h = rng:NextNumber(4, 7)
			local strand = MapKit.part(props, {
				Name = "Cilium",
				Size = Vector3.new(0.5, h, 0.5),
				CFrame = CFrame.new(position + Vector3.new(math.cos(a) * r, 3.8 + h / 2, math.sin(a) * r)),
				Color = CILIA,
				Material = M.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			})
			strand:SetAttribute("SwayAngle", rng:NextNumber(12, 20))
			strand:SetAttribute("SwaySpeed", rng:NextNumber(0.9, 1.4))
			CollectionService:AddTag(strand, "Sway")
		end
	end
	for _, p in
		{ { -95, 250 }, { -55, 232 }, { -15, 262 }, { 25, 228 }, { 55, 255 }, { -70, 200 }, { 0, 196 }, { 45, 180 } }
	do
		ciliaClump(at(p[1], p[2]))
	end
	-- Smaller clumps on the defenders' floor.
	for _, p in { { 40, -70 }, { -10, -170 }, { 70, -200 }, { 100, -60 } } do
		ciliaClump(at(p[1], p[2], 40))
	end

	-- 3. Objective A: the Mucus Gland in its bowl under the septum arch.
	local glandBase = at(GLAND.X, GLAND.Y, 30)
	local gland = MapKit.ball(props, "MucusGland", 20, glandBase + Vector3.new(0, 9, 0), MUCUS, M.Glass)
	gland.Transparency = 0.15
	gland:SetAttribute("PulseScale", 0.08)
	gland:SetAttribute("PulseSync", true)
	CollectionService:AddTag(gland, "Pulse")
	MapKit.light(gland, MUCUS, 55, 2.2)
	-- Mucus film in the bowl (slows).
	local film = MapKit.part(props, {
		Name = "MucusFilm",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 56, 56),
		CFrame = CFrame.new(glandBase + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = MUCUS,
		Material = M.Glass,
		Transparency = 0.3,
		CastShadow = false,
	})
	film:SetAttribute("SpeedMultiplier", 0.75)
	film:SetAttribute("Surface", "Mucus")

	-- 4. Mucus curtain (choke 2): translucent sheets hanging from above, three gaps.
	do
		local z = -150
		local gaps = { -2, 64, 124 }
		local edges = { -52 }
		for _, gx in gaps do
			table.insert(edges, gx - 11)
			table.insert(edges, gx + 11)
		end
		table.insert(edges, 160)
		local y0 = floorBase(z)
		for i = 1, #edges, 2 do
			local a, b = edges[i], edges[i + 1]
			if b - a > 1 then
				local sheet = MapKit.block(
					props,
					"MucusCurtain",
					Vector3.new(b - a, 60, 3),
					CFrame.new((a + b) / 2, y0 + 30, z),
					MUCUS,
					M.Glass
				)
				sheet.Transparency = 0.45
				sheet.CastShadow = false
				sheet:SetAttribute("PulseScale", 0.012)
				CollectionService:AddTag(sheet, "Pulse")
			end
		end
	end

	-- 5. Mucus pools on the floor (slow), mostly in the low meatus channel and the floor lanes.
	for _, p in
		{
			{ -110, -150, 26 },
			{ -120, -220, 22 },
			{ -95, -110, 20 },
			{ 10, 300, 24 },
			{ -20, 150, 20 },
			{ 130, 120, 18 },
			{ 60, -260, 22 },
		}
	do
		local pos = at(p[1], p[2], 60)
		local pool = MapKit.part(props, {
			Name = "MucusPool",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, p[3], p[3] * 1.3),
			CFrame = CFrame.new(pos + Vector3.new(0, 0.4, 0))
				* CFrame.Angles(0, rng:NextNumber(0, math.pi), math.pi / 2),
			Color = MUCUS,
			Material = M.Glass,
			Transparency = 0.25,
			CastShadow = false,
		})
		pool:SetAttribute("SpeedMultiplier", 0.6)
		pool:SetAttribute("Surface", "Mucus")
		MapKit.light(pool, MUCUS, 16, 0.6)
	end

	-- 6. Blood vessels running up the walls: glowing veins with light pools (no shadows).
	for i = 1, 10 do
		local side = if i % 2 == 0 then -1 else 1
		local z = -420 + (i - 1) * 90 + rng:NextNumber(-20, 20)
		local hw, _, cy = tube(z)
		local from = Vector3.new(side * (hw - 34), floorBase(z) + 8, z)
		local to = Vector3.new(side * (hw - 60), cy + 90, z + rng:NextNumber(-60, 60))
		local vessel = MapKit.tube(props, "Vessel", from, to, rng:NextNumber(2.5, 4), VESSEL, M.Neon)
		vessel.CanCollide = false
		vessel.CanQuery = false
		vessel.CastShadow = false
		vessel.Transparency = 0.25
		vessel:SetAttribute("PulseScale", 0.06)
		vessel:SetAttribute("PulseSync", true)
		CollectionService:AddTag(vessel, "Pulse")
		MapKit.light(vessel, Color3.fromRGB(255, 70, 80), 28, 0.9)
	end

	-- 7. Climbable cilia ropes: ledge front, ridge side, plateau cliff.
	MapKit.climbVine(
		props,
		at(-114, 120, 12) - Vector3.new(0, 1, 0),
		19,
		Vector3.xAxis,
		4,
		CILIA:Lerp(TISSUE_PART, 0.5)
	)
	MapKit.climbVine(
		props,
		at(-114, 280, 12) - Vector3.new(0, 1, 0),
		19,
		Vector3.xAxis,
		4,
		CILIA:Lerp(TISSUE_PART, 0.5)
	)
	for _, x in { -60, 0 } do
		local foot = at(x, -326, 45)
		MapKit.climbVine(
			props,
			foot - Vector3.new(0, 1, 0),
			58 - foot.Y + 1,
			Vector3.zAxis,
			4,
			Color3.fromRGB(200, 180, 150)
		)
	end

	-- 8. Objective B: the Olfactory Gateway on the plateau, nerve fibres rising into the dark.
	local coreFloor = at(0, -420, 70)
	local coreCenter = coreFloor + Vector3.new(0, 26, 0)
	MapKit.tube(
		props,
		"NerveStalk",
		coreFloor,
		coreCenter,
		9,
		NERVE:Lerp(Color3.fromRGB(120, 60, 40), 0.5),
		M.SmoothPlastic
	)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local fibre = MapKit.tube(
			props,
			"NerveFiber",
			coreCenter,
			coreCenter + Vector3.new(math.cos(a) * 70, 95, math.sin(a) * 40 - 40),
			3,
			NERVE,
			M.Neon
		)
		fibre.CanCollide = false
		fibre.CanQuery = false
		fibre.CastShadow = false
	end
	local core = MapKit.ball(props, "OlfactoryGateway", 24, coreCenter, NERVE, M.Neon)
	core:SetAttribute("PulseScale", 0.05)
	CollectionService:AddTag(core, "Pulse")
	local coreLight = MapKit.light(core, NERVE, 90, 3)
	coreLight.Shadows = true
	-- Bone ribs around the core: defender cover (6 tall: stop cover, mantle-able).
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + 0.3
		local p = coreFloor + Vector3.new(math.cos(a) * 40, 3, math.sin(a) * 34)
		MapKit.rounded(
			props,
			"GatewayRib",
			Vector3.new(11, 6, 4),
			CFrame.new(p) * CFrame.Angles(0, -a, 0),
			Color3.fromRGB(226, 204, 184),
			M.Limestone,
			1.6,
			{ Attributes = { Surface = "Hard" } }
		)
	end

	-- Spawns (rows on the generated floor).
	local function row(z: number, faceZ: number, top: number?): { CFrame }
		local list = {}
		for i = -3, 3 do
			local p = at(i * 14, z, top) + Vector3.new(0, 1, 0)
			table.insert(list, CFrame.lookAt(p, Vector3.new(p.X, p.Y, faceZ)))
		end
		return list
	end

	MapKit.resupply(props, at(60, 440), "Pathogen")
	MapKit.resupply(props, at(-60, 160), "Pathogen")
	MapKit.resupply(props, at(60, -100, 40), "Immune")
	MapKit.resupply(props, at(60, -445, 70), "Immune")

	local glandPos = glandBase
	local objectives: { any } = {
		{
			Id = "A",
			Name = "Mucus Gland",
			Kind = "Capture",
			Position = glandPos,
			Radius = 32,
			Height = 30,
			SpawnsAfter = {
				Pathogen = row(160, -400),
				Immune = row(-464, 0, 70),
			},
		},
		{
			Id = "B",
			Name = "Olfactory Gateway",
			Kind = "Core",
			Position = coreFloor,
			Radius = 36,
			Height = 50,
			Visual = core,
		},
	}

	return {
		Look = "Nostril",
		Spawns = {
			Pathogen = row(440, 0),
			Immune = row(-100, 400, 40),
		},
		Objectives = objectives,
		ArenaSpawns = {
			Pathogen = row(440, 0),
			Immune = row(-464, 0, 70),
		},
		ControlPoints = {
			{ Id = "A", Name = "Cilia Bed", Position = at(-20, 240), Radius = 28 },
			{ Id = "B", Name = "Mucus Gland", Position = glandPos, Radius = 30 },
			{ Id = "C", Name = "Meatus", Position = at(-40, -230, 45), Radius = 28 },
		},
	}
end

return NostrilStage
