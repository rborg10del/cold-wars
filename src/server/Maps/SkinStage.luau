--!strict
--[[
	SkinStage (ModuleScript, ServerScriptService.Server.Maps.SkinStage)
	Not auto-loaded. Arena map — THE SKIN (400 × 940), sculpted in smooth Terrain (TerrainKit).

	Rebuilt after the first Studio playtest: the old version was a grid of separate skin
	"cell" blocks with seams players fell into and got stuck. The surface is now one
	continuous sculpted skin with rolling hills disguised as pimples, a mole, pores and
	wrinkle trenches. Every edge is rounded (terrain); Parts are only used for round things
	(hairs, capillaries, the core) and invisible bounds.

	Layout (Pathogens attack from +Z toward −Z), same lanes as before:
	   +Z  PATHOGEN LANDING (spawn) on the rolled ridge of a wrinkle
	       left lane : FALLEN HAIR bridge (high ground, ramps at both ends)
	       mid lane  : open skin, capillary ridges + flake mounds as cover, pimple hills
	       right lane: PORE TUNNEL under the surface (z +270 → +20)
	  +140     stratum ridge (rounded) with three gates and two vault notches
	   +70 [A] HAIR FOLLICLE — capture in a shallow bowl at the foot of a giant hair,
	           keratin ledges either side for the defenders
	  −180     SWEAT GLAND pool + coiled duct
	  −330     membrane ridge with four gaps
	  −380 [B] BASEMENT MEMBRANE NODE — core on a rounded mound, overlooks at (±60, −420)
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)
local TerrainKit = require(script.Parent.TerrainKit)

local SkinStage = {}
SkinStage.Name = "The Skin"

local M = Enum.Material
local HAIR = Color3.fromRGB(78, 52, 38)
local CAPILLARY = Color3.fromRGB(220, 30, 50)
local SWEAT = Color3.fromRGB(120, 200, 255)
local MEMBRANE = Color3.fromRGB(176, 90, 220)
local SKIN_LIGHT = Color3.fromRGB(255, 205, 186)

local HALF_WIDTH = 200
local Z_MIN, Z_MAX = -470, 470
local noise = math.noise

local FOLLICLE = Vector3.new(20, 0, 70)
local GLAND = Vector3.new(-60, 0, -180)
local CORE = Vector3.new(0, 0, -380)
local TUNNEL_X = 135

-- Gentle rolling skin: broad swells plus fine bumps; rises into skin folds at the sides.
local function groundY(x: number, z: number): number
	local y = noise(x * 0.012, z * 0.012, 2.7) * 4 + noise(x * 0.045, z * 0.045, 8.3) * 0.8
	local fold = math.abs(x) - (HALF_WIDTH - 15)
	if fold > 0 then
		y += math.min(fold * fold * 0.05, 70)
	end
	-- Spawn ends stay calm for clean spawning.
	local calm = math.clamp((math.abs(z) - 400) / 40, 0, 1)
	return y * (1 - 0.7 * calm)
end

local function base(x: number, y: number, z: number): (number, Enum.Material)
	local d = y - groundY(x, z)
	local n = noise(x * 0.03 + 3, z * 0.03, 4.4)
	local mat: Enum.Material
	if d < -6 then
		mat = M.Ground -- dermis under the surface (pits, tunnel walls)
	elseif n > 0.38 then
		mat = M.Salt -- dry flaking patches
	elseif n < -0.4 then
		mat = M.Ground
	else
		mat = M.Sand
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

-- Pimple hills: { x, z, radius, height, whitehead? } — rounded high ground across the lanes.
local PIMPLES: { { x: number, z: number, r: number, h: number, head: boolean } } = {
	{ x = 60, z = 330, r = 26, h = 11, head = true },
	{ x = -50, z = 250, r = 20, h = 7, head = false },
	{ x = 160, z = 110, r = 24, h = 12, head = true },
	{ x = -40, z = -40, r = 22, h = 9, head = true },
	{ x = 120, z = -110, r = 26, h = 10, head = false },
	{ x = -150, z = -100, r = 24, h = 12, head = true },
	{ x = 70, z = -250, r = 20, h = 8, head = true },
}
local MOLE = { -140, -250, 42, 16 }

local function buildTerrain(): TerrainKit.Sculpt
	local sculpt = TerrainKit.new(base)

	-- Pimples: a broad swollen base and a pale head.
	for i, p in PIMPLES do
		local c = Vector3.new(p.x, groundY(p.x, p.z) - p.h * 0.6, p.z)
		sculpt:add(
			TerrainKit.noisy(TerrainKit.ellipsoid(c, Vector3.new(p.r, p.h * 1.6, p.r)), 1.2, 0.06, i),
			M.Ground,
			10
		)
		if p.head then
			sculpt:paint(TerrainKit.sphere(c + Vector3.new(0, p.h * 1.6, 0), p.r * 0.35), M.Glacier)
		end
	end
	-- The mole: a big dark rounded hill on the left, high ground over B's approach.
	do
		local c = Vector3.new(MOLE[1], groundY(MOLE[1], MOLE[2]) - MOLE[4] * 0.5, MOLE[2])
		sculpt:add(
			TerrainKit.noisy(TerrainKit.ellipsoid(c, Vector3.new(MOLE[3], MOLE[4] * 1.5, MOLE[3] * 0.9)), 1.5, 0.07, 9),
			M.Basalt,
			12
		)
	end

	-- Fallen hair bridge (left lane): a lying hair, walkable on top (y ≈ 24), ramps at both ends.
	sculpt:add(TerrainKit.capsule(Vector3.new(-120, 12, 300), Vector3.new(-120, 12, -40), 12), M.Wood, 4)
	sculpt:add(TerrainKit.slab(-128, -112, 300, 362, rampZ(362, 0, 300, 24), -6, 26, 3), M.Sand, 6)
	sculpt:add(TerrainKit.slab(-128, -112, -102, -40, rampZ(-102, 0, -40, 24), -6, 26, 3), M.Sand, 6)
	-- Drop points under the bridge (mantle up): rounded tissue lumps.
	for _, z in { 200, 80 } do
		sculpt:add(TerrainKit.box(Vector3.new(-100, 4, z), Vector3.new(6, 5, 6), 3), M.Ground, 2)
		sculpt:add(TerrainKit.box(Vector3.new(-139, 8, z - 30), Vector3.new(5, 9, 5), 3), M.Ground, 2)
	end

	-- Pore tunnel (right lane): pore mouths slope down into a tube under the surface.
	local TY = -20
	sculpt:carve(TerrainKit.capsule(Vector3.new(TUNNEL_X, TY, 268), Vector3.new(TUNNEL_X, TY, 22), 11), 4)
	sculpt:carve(TerrainKit.capsule(Vector3.new(TUNNEL_X, 4, 330), Vector3.new(TUNNEL_X, TY, 268), 11), 4)
	sculpt:carve(TerrainKit.capsule(Vector3.new(TUNNEL_X, TY, 22), Vector3.new(TUNNEL_X, 4, -40), 11), 4)
	sculpt:paint(TerrainKit.capsule(Vector3.new(TUNNEL_X, TY, 280), Vector3.new(TUNNEL_X, TY, 10), 15), M.Slate)
	-- Flat walkable floor inside the tube.
	sculpt:add(TerrainKit.slab(TUNNEL_X - 9, TUNNEL_X + 9, 22, 268, flat(TY - 7), TY - 14, TY - 7, 0), M.Slate, 2)

	-- Stratum ridge at z 140: rounded wall with gates (left, centre, right) and vault notches.
	local RIDGE_Z = 140
	local segments = {
		{ -200, -150, 10 },
		{ -90, -66, 10 },
		{ -66, -54, 3.5 },
		{ -54, -18, 10 },
		{ 18, 54, 10 },
		{ 54, 66, 3.5 },
		{ 66, 110, 10 },
		{ 160, 210, 10 },
	}
	for _, seg in segments do
		local r = 4
		local cy = seg[3] - r
		local x0, x1 = seg[1] + r, seg[2] - r
		sculpt:add(
			TerrainKit.capsule(Vector3.new(x0, cy, RIDGE_Z), Vector3.new(x1, cy, RIDGE_Z), r),
			if seg[3] < 5 then M.Salt else M.Ground,
			3
		)
		if seg[3] >= 5 then
			-- Fill under the rounded top so the wall reaches the ground.
			sculpt:add(
				TerrainKit.box(
					Vector3.new((x0 + x1) / 2, cy / 2, RIDGE_Z),
					Vector3.new((x1 - x0) / 2, cy / 2 + 2, r),
					1
				),
				M.Ground,
				3
			)
		end
	end

	-- A: the follicle bowl around the giant hair; keratin ledges either side for defenders.
	sculpt:carve(TerrainKit.ellipsoid(FOLLICLE + Vector3.new(0, 2, 0), Vector3.new(30, 7, 30)), 8)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		local p = FOLLICLE + Vector3.new(math.cos(a) * 20, -1, math.sin(a) * 20)
		sculpt:add(TerrainKit.sphere(p, 5.5), M.Ground, 4)
	end
	for _, x in { -75, 95 } do
		sculpt:add(TerrainKit.slab(x - 13, x + 13, 9, 31, flat(10), -6, 10, 4), M.Salt, 6)
		sculpt:add(TerrainKit.slab(x - 6, x + 6, -30, 9, rampZ(-30, 0, 9, 10), -6, 10, 2), M.Salt, 6)
		-- Low lip facing the attackers (rounded parapet).
		sculpt:add(TerrainKit.capsule(Vector3.new(x - 10, 11.5, 29), Vector3.new(x + 10, 11.5, 29), 2.5), M.Salt, 2)
	end

	-- Flake mounds in the middle lane: low rounded cover, staggered (not a corridor).
	local walls = { { 40, 330 }, { -35, 270 }, { 35, 215 }, { 30, -110 }, { -30, -150 }, { 35, -215 } }
	for i, w in walls do
		local h = if i % 2 == 0 then 6 else 4
		sculpt:add(
			TerrainKit.box(
				Vector3.new(w[1], groundY(w[1], w[2]) + h / 2 - 1, w[2]),
				Vector3.new(8, h / 2 + 1, 2.5),
				2.4,
				(i * 0.37) % 0.5 - 0.25
			),
			M.Salt,
			3
		)
	end
	-- Keratin flake clusters (rounded lumps) so open ground has fights, not sniper alleys.
	local clusters = { { 30, 300 }, { -40, 160 }, { 60, 20 }, { -90, -320 }, { 100, -360 } }
	for ci, c in clusters do
		for k = 1, 3 do
			local a = ci * 2.1 + k * 2.3
			local p = Vector3.new(c[1] + math.cos(a) * 10, 0, c[2] + math.sin(a) * 10)
			local h = 3 + (k % 3) * 2
			sculpt:add(
				TerrainKit.box(p + Vector3.new(0, groundY(p.X, p.Z) + h / 2, 0), Vector3.new(3, h / 2 + 1, 6), 2.5, a),
				M.Salt,
				3
			)
		end
	end

	-- Wrinkle trenches on the outer lanes (natural cover), pores as small pits.
	for _, t in { { -175, 380, -120, 340 }, { 120, 60, 185, 30 }, { -185, -10, -130, -40 }, { 130, -300, 190, -330 } } do
		sculpt:carve(TerrainKit.capsule(Vector3.new(t[1], -2, t[2]), Vector3.new(t[3], -2, t[4]), 5), 4)
	end
	for _, p in { { -170, 200 }, { 170, 240 }, { -20, 60 }, { 90, -20 }, { -110, -170 }, { 160, -230 } } do
		local gy = groundY(p[1], p[2])
		sculpt:carve(TerrainKit.sphere(Vector3.new(p[1], gy + 1, p[2]), 6), 3)
		sculpt:paint(TerrainKit.sphere(Vector3.new(p[1], gy - 4, p[2]), 9), M.Basalt)
	end

	-- Sweat gland: a smooth bowl.
	sculpt:carve(TerrainKit.ellipsoid(GLAND + Vector3.new(0, 1, 0), Vector3.new(22, 7, 22)), 8)

	-- B: membrane ridge with four gaps, the core mound, two overlooks with ramps.
	for _, x in { -150, -70, 70, 150 } do
		sculpt:add(TerrainKit.capsule(Vector3.new(x - 20, 6, -330), Vector3.new(x + 20, 6, -330), 6), M.Glacier, 4)
		sculpt:add(TerrainKit.capsule(Vector3.new(x - 18, 16, -330), Vector3.new(x + 18, 16, -330), 5), M.Glacier, 4)
	end
	sculpt:add(TerrainKit.ellipsoid(CORE + Vector3.new(0, -2, 0), Vector3.new(16, 10, 16)), M.Ground, 6)
	for _, x in { -60, 60 } do
		sculpt:add(TerrainKit.slab(x - 15, x + 15, -430, -410, flat(14), -6, 14, 4), M.Salt, 6)
		sculpt:add(TerrainKit.slab(x - 5, x + 5, -410, -378, rampZ(-378, 0, -410, 14), -6, 14, 2), M.Salt, 6)
	end
	return sculpt
end

function SkinStage.build(parent: Instance)
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = parent

	local sculpt = buildTerrain()
	local stats = sculpt:write(
		workspace.Terrain,
		Vector3.new(-HALF_WIDTH - 60, -48, Z_MIN - 60),
		Vector3.new(HALF_WIDTH + 60, 100, Z_MAX + 60),
		{ Shell = 16 }
	)
	print(
		`[SkinStage] terrain: {stats.Written} chunks, {stats.Blocks} surface blocks, {stats.Voxels} voxels evaluated, {string.format(
			"%.2f",
			stats.Seconds
		)} s`
	)

	local function at(x: number, z: number, top: number?): Vector3
		return Vector3.new(x, sculpt:groundY(x, z, top or 40), z)
	end

	-- Bounds.
	for side = -1, 1, 2 do
		MapKit.part(parent, {
			Name = "Boundary",
			Size = Vector3.new(4, 400, Z_MAX - Z_MIN + 80),
			CFrame = CFrame.new(side * (HALF_WIDTH + 2), 190, 0),
			Transparency = 1,
		})
	end
	for _, z in { Z_MIN - 2, Z_MAX + 2 } do
		MapKit.part(parent, {
			Name = "Boundary",
			Size = Vector3.new(HALF_WIDTH * 2 + 80, 400, 4),
			CFrame = CFrame.new(0, 190, z),
			Transparency = 1,
		})
	end

	-- Giant hairs rising out of the skin (round shafts with cuticle bands).
	local function hair(root: Vector3, lean: Vector3, diameter: number)
		local top = root + (Vector3.yAxis + lean).Unit * 450
		MapKit.tube(props, "HairShaft", root - Vector3.new(0, 8, 0), top, diameter, HAIR, M.Wood)
			:SetAttribute("Surface", "Hard")
		for i = 1, 6 do
			local p = root:Lerp(top, i / 9)
			local band = MapKit.tube(
				props,
				"Cuticle",
				p,
				p + (top - root).Unit * 3,
				diameter + 1.5,
				HAIR:Lerp(Color3.new(), 0.2),
				M.Wood
			)
			band.CanCollide = false
		end
	end
	hair(at(FOLLICLE.X, FOLLICLE.Z), Vector3.new(0.15, 0, -0.25), 30)
	hair(at(-165, 420), Vector3.new(0.3, 0, 0.1), 22)
	hair(at(150, -260), Vector3.new(-0.25, 0, 0.2), 28)
	hair(at(60, 395), Vector3.new(-0.2, 0, 0.3), 22)
	-- Hairs sprouting from the mole.
	for i = 1, 3 do
		local root = at(MOLE[1] + (i - 2) * 12, MOLE[2] + (i % 2) * 10, 80)
		MapKit.tube(
			props,
			"MoleHair",
			root - Vector3.new(0, 3, 0),
			root + Vector3.new(i * 4 - 8, 70, 10),
			3,
			HAIR,
			M.Wood
		).CanCollide =
			false
	end

	-- Capillary ridges: red vessels lying on the skin (round, vaultable cover).
	local function capillary(points: { Vector3 })
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local tube = MapKit.tube(props, "Capillary", a, b, 6, CAPILLARY, M.Glass)
			tube.Transparency = 0.15
			MapKit.ball(props, "CapillaryJoint", 6, b, CAPILLARY, M.Glass).Transparency = 0.15
			local core = MapKit.tube(props, "CapillaryGlow", a, b, 2.5, Color3.fromRGB(255, 80, 90), M.Neon)
			core.CanCollide = false
			core.CanQuery = false
		end
	end
	local function lane(xs: { number }, zs: { number }): { Vector3 }
		local list = {}
		for i, x in xs do
			table.insert(list, at(x, zs[i]) + Vector3.new(0, 1.5, 0))
		end
		return list
	end
	capillary(lane({ -190, -60, 20, 90 }, { 220, 200, 230, 190 }))
	capillary(lane({ -90, -10, 70, 190 }, { -20, -50, -30, -60 }))
	capillary(lane({ -190, -80, 40, 190 }, { -250, -280, -250, -290 }))

	-- Tunnel lighting: pink glow strips along the pore tunnel roof.
	for z = 40, 250, 42 do
		local lamp =
			MapKit.ball(props, "PoreLight", 2, Vector3.new(TUNNEL_X, -10.5, z), Color3.fromRGB(255, 150, 170), M.Neon)
		lamp.CanCollide = false
		lamp.CanQuery = false
		MapKit.light(lamp, Color3.fromRGB(255, 140, 160), 30, 1.5)
	end

	-- Sweat gland: glossy pool film, coiled duct (round tubes) and glow.
	do
		local floor = at(GLAND.X, GLAND.Z)
		local pool = MapKit.part(props, {
			Name = "SweatFilm",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, 40, 40),
			CFrame = CFrame.new(floor + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = SWEAT,
			Material = M.Glass,
			Transparency = 0.45,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		pool:SetAttribute("SpeedMultiplier", 0.75)
		local previous: Vector3? = nil
		for i = 0, 28 do
			local t = i / 28
			local angle = t * math.pi * 6
			local point = floor + Vector3.new(math.cos(angle) * 9, 4 + t * 70, math.sin(angle) * 9)
			if previous then
				MapKit.tube(props, "SweatDuct", previous, point, 5, SWEAT:Lerp(SKIN_LIGHT, 0.4), M.Glass).Transparency =
					0.2
			end
			previous = point
		end
		local glow = MapKit.ball(props, "GlandGlow", 6, floor + Vector3.new(0, 78, 0), SWEAT, M.Neon)
		MapKit.light(glow, SWEAT, 60, 2)
	end

	-- Climb vines on the bridge drop points (mantle shortcuts onto the fallen hair).
	for _, z in { 200, 80 } do
		MapKit.climbVine(props, Vector3.new(-133, at(-133, z - 30).Y - 1, z - 30), 18, Vector3.xAxis, 3, HAIR)
	end

	-- Drifting skin dust in the air.
	local dust = MapKit.part(props, {
		Name = "AirDust",
		Size = Vector3.new(HALF_WIDTH * 2, 1, Z_MAX - Z_MIN),
		CFrame = CFrame.new(0, 60, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 40
	emitter.Lifetime = NumberRange.new(10, 16)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new(1.2)
	emitter.Transparency = NumberSequence.new(0.6)
	emitter.Color = ColorSequence.new(SKIN_LIGHT)
	emitter.LightEmission = 0.3
	emitter.Parent = dust

	-- B: the Basement Membrane Node.
	local coreFloor = at(CORE.X, CORE.Z)
	local core = MapKit.ball(props, "MembraneNode", 30, coreFloor + Vector3.new(0, 18, 0), MEMBRANE, M.Neon)
	core:SetAttribute("PulseScale", 0.04)
	CollectionService:AddTag(core, "Pulse")
	MapKit.light(core, MEMBRANE, 80, 3)

	-- Spawns.
	local function row(z: number, faceZ: number): { CFrame }
		local list = {}
		for i = -3, 3 do
			local p = at(i * 16, z) + Vector3.new(0, 1, 0)
			table.insert(list, CFrame.lookAt(p, Vector3.new(p.X, p.Y, faceZ)))
		end
		return list
	end

	MapKit.resupply(props, at(70, 440), "Pathogen")
	MapKit.resupply(props, at(70, 260), "Pathogen")
	MapKit.resupply(props, at(70, -60), "Immune")
	MapKit.resupply(props, at(80, -445), "Immune")

	local follicleFloor = at(FOLLICLE.X + 20, FOLLICLE.Z)
	local objectives: { any } = {
		{
			Id = "A",
			Name = "Hair Follicle",
			Kind = "Capture",
			Position = follicleFloor,
			Radius = 30,
			Height = 30,
			SpawnsAfter = {
				Pathogen = row(260, -400),
				Immune = row(-445, 0),
			},
		},
		{
			Id = "B",
			Name = "Basement Membrane Node",
			Kind = "Core",
			Position = coreFloor,
			Radius = 34,
			Height = 40,
			Visual = core,
		},
	}

	return {
		Look = "Face",
		Spawns = {
			Pathogen = row(440, 0),
			Immune = row(-60, 400),
		},
		Objectives = objectives,
		ArenaSpawns = {
			Pathogen = row(440, 0),
			Immune = row(-445, 0),
		},
		ControlPoints = {
			{ Id = "A", Name = "Capillary Crossing", Position = at(-60, 210), Radius = 24 },
			{ Id = "B", Name = "Hair Follicle", Position = follicleFloor, Radius = 30 },
			{ Id = "C", Name = "The Mole", Position = at(MOLE[1], MOLE[2], 80), Radius = 26 },
		},
	}
end

return SkinStage
