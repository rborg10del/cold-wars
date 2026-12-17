--!strict
--[[
	NoseStage (ModuleScript, ServerScriptService.Server.Maps.NoseStage)
	Not auto-loaded. Stage 1 — THE NOSE (outside): Pathogens land on the giant face and fight up
	the upper lip into the nostrils. Layout: docs/OVERHAUL_PLAN.md §7, docs/MAPS.md.

	Sculpted smooth Terrain (TerrainKit), open sky. The nose rises at −Z as a mountain that
	leans out over the approach; its two nostrils are caves at the foot of it. Attackers start
	on the rolled edge of the upper lip (+Z) and climb 40 studs to the nostrils.

	Lanes (attackers' view):
	  left   = cheek slope: pores, a skin crease trench, the mole (high ground), facial hairs
	  middle = the philtrum: a groove between two philtral ridges (ridges are cover + high line)
	  right  = cheek slope: pores, crease trench, hair stand
	Moustache stubble near the lip breaks the first sightlines.

	Objectives: A "Nasal Sill" (raised fold in front of the nostrils, overlooked by the two
	alar ledges) → B "Vestibule" core inside the right nostril. The left nostril is a flank:
	a tunnel through the columella joins it to the right nostril behind the core.
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)
local TerrainKit = require(script.Parent.TerrainKit)

local NoseStage = {}
NoseStage.Name = "The Nose"

local M = Enum.Material
local HAIR = Color3.fromRGB(58, 40, 30)
local VESTIBULE = Color3.fromRGB(255, 150, 120)

local ss = TerrainKit.smoothstep
local noise = math.noise

local Z_FRONT, Z_BACK = 478, -612

-- Upper lip / cheek ground height.
local function groundBase(z: number): number
	return 40 * ss(350, -330, z)
end
local function groundY(x: number, z: number): number
	local y = groundBase(z) + noise(x * 0.015, z * 0.015, 1.3) * 2.5 + noise(x * 0.05, z * 0.05, 5.1) * 0.7
	local cheek = math.abs(x) - 170
	if cheek > 0 then
		y += cheek * cheek * 0.02
	end
	return y
end

local function base(x: number, y: number, z: number): (number, Enum.Material)
	local fy = groundY(x, z)
	local d = y - fy
	local n = noise(x * 0.025 + 7, y * 0.025, z * 0.025)
	local mat: Enum.Material
	if z > 380 then
		mat = M.Mud -- lip
	elseif n > 0.35 then
		mat = M.Salt -- dry flakes
	elseif n < -0.38 then
		mat = M.Ground -- slightly ruddy skin
	else
		mat = M.Sand -- skin
	end
	return d, mat
end

local function flat(h: number): (number, number) -> number
	return function()
		return h
	end
end
local function rampZ(z0: number, h0: number, z1: number, h1: number): (number, number) -> number
	return function(_, z)
		return h0 + (h1 - h0) * math.clamp((z - z0) / (z1 - z0), 0, 1)
	end
end

-- Spawn columns that avoid the philtral ridges (x ±42).
local OPEN_XS = { -84, -72, -18, -6, 6, 18, 72 }

local NOSE_CENTER = Vector3.new(0, 300, -650)
local NOSTRILS = { -72, 72 }

local function buildTerrain(): TerrainKit.Sculpt
	local sculpt = TerrainKit.new(base)

	-- The nose: a leaning mountain of skin with an oily sheen, alar wings beside the nostrils.
	sculpt:add(TerrainKit.noisy(TerrainKit.ellipsoid(NOSE_CENTER, Vector3.new(230, 420, 330)), 6, 0.012, 3), M.Sand, 20)
	sculpt:paint(TerrainKit.ellipsoid(NOSE_CENTER + Vector3.new(0, 120, 120), Vector3.new(150, 200, 260)), M.Glacier)
	for _, side in { -1, 1 } do
		sculpt:add(
			TerrainKit.noisy(TerrainKit.sphere(Vector3.new(side * 138, 60, -400), 88), 3, 0.03, side + 4),
			M.Sand,
			16
		)
		-- Alar ledge: defender balcony at the foot of each wing, ramp down toward A.
		sculpt:add(TerrainKit.slab(side * 150 - 32, side * 150 + 32, -306, -236, flat(64), 20, 64, 6), M.Ground, 6)
		sculpt:add(
			TerrainKit.slab(side * 150 - 25, side * 150 + 25, -236, -150, rampZ(-236, 64, -150, 30), 0, 64, 4),
			M.Ground,
			6
		)
	end

	-- Nostrils: caves rising into the nose; a cross tunnel through the columella joins them.
	for _, x in NOSTRILS do
		sculpt:carve(TerrainKit.capsule(Vector3.new(x, 68, -350), Vector3.new(x, 92, -640), 34, 30), 6)
		sculpt:paint(TerrainKit.capsule(Vector3.new(x, 68, -350), Vector3.new(x, 92, -640), 42, 38), M.Slate)
	end
	sculpt:carve(TerrainKit.capsule(Vector3.new(-72, 76, -540), Vector3.new(72, 76, -540), 13), 4)

	-- Lip roll at the attackers' end (spawn rise), philtral ridges down the middle.
	sculpt:add(TerrainKit.capsule(Vector3.new(-260, 6, 432), Vector3.new(260, 6, 432), 26), M.Mud, 10)
	for _, x in { -42, 42 } do
		local shape = TerrainKit.capsule(Vector3.new(x, 2, 360), Vector3.new(x, 44, -320), 12, 13)
		sculpt:add(TerrainKit.noisy(shape, 1.2, 0.06, x), M.Sand, 8)
	end
	-- Philtrum groove: carved a little below the ground between the ridges.
	sculpt:carve(TerrainKit.capsule(Vector3.new(0, -11, 340), Vector3.new(0, 29, -300), 16, 16), 8)

	-- A: the Nasal Sill, a rounded fold across the middle in front of the nostrils.
	sculpt:add(
		TerrainKit.capsule(Vector3.new(-70, groundBase(-90) - 2, -90), Vector3.new(70, groundBase(-90) - 2, -90), 13),
		M.Sand,
		10
	)

	-- The mole: a dark rounded hill on the left cheek (high ground over the left lane and A).
	sculpt:add(
		TerrainKit.noisy(
			TerrainKit.ellipsoid(Vector3.new(-118, groundBase(40) - 8, 40), Vector3.new(44, 22, 38)),
			1.5,
			0.08,
			11
		),
		M.Basalt,
		10
	)

	-- Skin crease trenches on both outer lanes (natural cover), and pores (pits).
	for _, x in { -112, 112 } do
		sculpt:carve(
			TerrainKit.capsule(
				Vector3.new(x - 50, groundBase(170) - 2, 182),
				Vector3.new(x + 50, groundBase(150) - 2, 152),
				7
			),
			4
		)
		sculpt:carve(
			TerrainKit.capsule(
				Vector3.new(x - 45, groundBase(-140) - 2, -122),
				Vector3.new(x + 45, groundBase(-150) - 2, -152),
				6
			),
			4
		)
	end
	local pores = {
		{ -140, 280 },
		{ -90, 230 },
		{ 130, 300 },
		{ 95, 60 },
		{ 150, -20 },
		{ -150, -40 },
		{ -100, -200 },
		{ 120, -210 },
	}
	for _, p in pores do
		local gy = groundBase(p[2])
		sculpt:carve(TerrainKit.sphere(Vector3.new(p[1], gy + 2, p[2]), 9), 3)
		sculpt:paint(TerrainKit.sphere(Vector3.new(p[1], gy - 4, p[2]), 12), M.Basalt)
	end
	return sculpt
end

function NoseStage.build(parent: Instance)
	local rng = Random.new(1101)
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = parent

	local sculpt = buildTerrain()
	local stats =
		sculpt:write(workspace.Terrain, Vector3.new(-330, -40, -1000), Vector3.new(330, 740, 500), { Shell = 16 })
	print(
		`[NoseStage] terrain: {stats.Written} chunks, {stats.Blocks} surface blocks, {stats.Voxels} voxels evaluated, {string.format(
			"%.2f",
			stats.Seconds
		)} s`
	)

	local function at(x: number, z: number, top: number?): Vector3
		return Vector3.new(x, sculpt:groundY(x, z, top or (groundBase(z) + 30)), z)
	end

	-- Play-space ends and sides (cheeks rise steeply, but keep a hard edge too).
	for _, z in { Z_FRONT, Z_BACK } do
		MapKit.part(
			parent,
			{ Name = "Boundary", Size = Vector3.new(700, 400, 4), CFrame = CFrame.new(0, 150, z), Transparency = 1 }
		)
	end
	for _, x in { -232, 232 } do
		MapKit.part(
			parent,
			{ Name = "Boundary", Size = Vector3.new(4, 400, 1200), CFrame = CFrame.new(x, 150, -60), Transparency = 1 }
		)
	end
	MapKit.part(
		parent,
		{
			Name = "Ceiling",
			Size = Vector3.new(700, 4, 1200),
			CFrame = CFrame.new(0, 200, -60),
			Transparency = 1,
			CanQuery = false,
		}
	)

	-- Moustache stubble near the lip: thick, colliding hairs (cover for the landing).
	for _ = 1, 16 do
		local x = rng:NextNumber(-180, 180)
		local z = rng:NextNumber(250, 360)
		if math.abs(x) < 30 then
			x += if x < 0 then -34 else 34 -- keep the philtrum groove open
		end
		local root = at(x, z) - Vector3.new(0, 3, 0)
		local tip = root + Vector3.new(rng:NextNumber(-20, 20), rng:NextNumber(55, 85), rng:NextNumber(10, 40))
		MapKit.tube(props, "Stubble", root, tip, rng:NextNumber(5, 7), HAIR, M.Wood):SetAttribute("Surface", "Hard")
	end
	-- Fine facial hairs on the cheeks (thin, swaying, decorative).
	for _ = 1, 40 do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x = side * rng:NextNumber(95, 200)
		local z = rng:NextNumber(-240, 300)
		local root = at(x, z)
		local height = rng:NextNumber(40, 75)
		local hair = MapKit.tube(
			props,
			"VellusHair",
			root,
			root + Vector3.new(side * rng:NextNumber(4, 14), height, rng:NextNumber(-8, 8)),
			1.4,
			Color3.fromRGB(150, 120, 100),
			M.SmoothPlastic
		)
		hair.CanCollide = false
		hair.CanQuery = false
		hair.CastShadow = false
		hair:SetAttribute("SwayAngle", rng:NextNumber(4, 8))
		hair:SetAttribute("SwaySpeed", rng:NextNumber(0.3, 0.6))
		CollectionService:AddTag(hair, "Sway")
	end
	-- Skin flake cover on the outer lanes: low (vaultable) and tall (stop) plates.
	for _, p in
		{
			{ -150, 150, 3.8 },
			{ -80, 100, 7 },
			{ 150, 230, 3.8 },
			{ 80, 120, 7 },
			{ -60, -20, 3.8 },
			{ 60, -40, 3.8 },
			{ -140, -110, 7 },
			{ 150, -160, 7 },
		}
	do
		local pos = at(p[1], p[2])
		local flake = MapKit.block(
			props,
			"SkinFlake",
			Vector3.new(rng:NextNumber(12, 18), p[3], 2.5),
			CFrame.new(pos + Vector3.new(0, p[3] / 2 - 0.5, 0))
				* CFrame.Angles(rng:NextNumber(-0.08, 0.08), rng:NextNumber(-0.6, 0.6), rng:NextNumber(-0.1, 0.1)),
			Color3.fromRGB(240, 214, 196),
			M.Salt
		)
		flake:SetAttribute("Surface", "Hard")
	end
	-- Sweat beads: glossy droplets (slowing puddle + glow) on the cheeks.
	for _, p in { { -120, 200 }, { 140, 120 }, { -160, -150 } } do
		local pos = at(p[1], p[2])
		local bead =
			MapKit.ball(props, "SweatBead", 16, pos + Vector3.new(0, 3, 0), Color3.fromRGB(200, 230, 255), M.Glass)
		bead.Transparency = 0.35
		bead.CanCollide = false
		bead.CastShadow = false
		local pool = MapKit.part(props, {
			Name = "SweatFilm",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, 30, 30),
			CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = Color3.fromRGB(200, 230, 255),
			Material = M.Glass,
			Transparency = 0.4,
			CastShadow = false,
		})
		pool:SetAttribute("SpeedMultiplier", 0.75)
	end

	-- Climbable hair strands up the alar ledges (shortcuts to the defender balconies).
	for _, side in { -1, 1 } do
		local foot = at(side * 150, -232, 60)
		MapKit.climbVine(props, foot - Vector3.new(0, 1, 0), 64 - foot.Y + 1, Vector3.zAxis, 4, HAIR)
	end

	-- Nostril mouths: warm light spilling out, airflow visible on the breath (particles).
	for _, x in NOSTRILS do
		local mouth = MapKit.part(props, {
			Name = "NostrilAir",
			Size = Vector3.new(50, 50, 4),
			CFrame = CFrame.new(x, 70, -360),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
		})
		local emitter = Instance.new("ParticleEmitter")
		emitter.EmissionDirection = Enum.NormalId.Back -- +Z, out of the nose
		emitter.Rate = 25
		emitter.Speed = NumberRange.new(20, 40)
		emitter.Lifetime = NumberRange.new(3, 5)
		emitter.Size = NumberSequence.new(0.5)
		emitter.Transparency = NumberSequence.new(0.6)
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 240, 230))
		emitter.Parent = mouth
		local glow = MapKit.ball(props, "VestibuleGlow", 6, Vector3.new(x, 80, -470), VESTIBULE, M.Neon)
		glow.CanCollide = false
		glow.CanQuery = false
		MapKit.light(glow, VESTIBULE, 60, 1.8)
	end

	-- B: the Vestibule gate inside the right nostril.
	local coreFloor = at(72, -470, 100)
	local coreCenter = coreFloor + Vector3.new(0, 16, 0)
	local core = MapKit.ball(props, "VestibuleGate", 18, coreCenter, VESTIBULE, M.Neon)
	core:SetAttribute("PulseScale", 0.06)
	core:SetAttribute("PulseSync", true)
	CollectionService:AddTag(core, "Pulse")
	MapKit.light(core, VESTIBULE, 70, 2.5).Shadows = true
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local hairRoot = coreFloor + Vector3.new(math.cos(a) * 26, -2, math.sin(a) * 22)
		MapKit.tube(
			props,
			"VestibuleHair",
			hairRoot,
			hairRoot + Vector3.new(math.cos(a) * 6, 34, math.sin(a) * 6 + 8),
			4,
			HAIR,
			M.Wood
		)
	end

	local function row(z: number, faceZ: number, xs: { number }?, top: number?): { CFrame }
		local list = {}
		for _, x in xs or { -42, -28, -14, 0, 14, 28, 42 } do
			local p = at(x, z, top) + Vector3.new(0, 1, 0)
			table.insert(list, CFrame.lookAt(p, Vector3.new(p.X, p.Y, faceZ)))
		end
		return list
	end
	-- After A falls the Immune respawn deep in both nostrils.
	local nostrilSpawns = {}
	for _, x in NOSTRILS do
		for _, dx in { -12, 0, 12 } do
			local p = at(x + dx, -590, 105) + Vector3.new(0, 1, 0)
			table.insert(nostrilSpawns, CFrame.lookAt(p, p + Vector3.zAxis))
		end
	end

	MapKit.resupply(props, at(70, 440, 60), "Pathogen")
	MapKit.resupply(props, at(-70, 120), "Pathogen")
	MapKit.resupply(props, at(0, -230), "Immune")
	MapKit.resupply(props, at(-72, -580, 105), "Immune")

	local sillPos = at(0, -90, 80)
	local objectives: { any } = {
		{
			Id = "A",
			Name = "Nasal Sill",
			Kind = "Capture",
			Position = sillPos,
			Radius = 34,
			Height = 30,
			SpawnsAfter = {
				Pathogen = row(120, -400, OPEN_XS),
				Immune = nostrilSpawns,
			},
		},
		{
			Id = "B",
			Name = "Vestibule",
			Kind = "Core",
			Position = coreFloor,
			Radius = 30,
			Height = 40,
			Visual = core,
		},
	}

	return {
		Look = "Face",
		Spawns = {
			Pathogen = row(440, 0, nil, 80),
			Immune = row(-220, 400, OPEN_XS),
		},
		Objectives = objectives,
		ArenaSpawns = {
			Pathogen = row(440, 0, nil, 80),
			Immune = nostrilSpawns,
		},
		ControlPoints = {
			{ Id = "A", Name = "Mole", Position = at(-118, 40, 80), Radius = 30 },
			{ Id = "B", Name = "Philtrum", Position = at(0, 120), Radius = 28 },
			{ Id = "C", Name = "Nasal Sill", Position = sillPos, Radius = 30 },
		},
	}
end

return NoseStage
