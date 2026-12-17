--!strict
--[[
	SkinStage (ModuleScript, ServerScriptService.Server.Maps.SkinStage)
	Not auto-loaded. Stage 1 — THE SKIN, built entirely from code.

	Scale: players are ~5 studs tall; the map is 400 × 940 studs. Skin cells are
	40-stud plates, hairs are 30-stud-thick shafts rising 450 studs, and a pore
	is a 40-stud-wide tunnel running under the surface.

	Layout (Pathogens attack from +Z toward −Z):

	   +Z  PATHOGEN LANDING ZONE (spawn)
	       │   left lane: FALLEN HAIR bridge (high ground)
	       │   mid lane : open skin plates, capillary ridges as low cover
	       │   right lane: PORE TUNNEL (underground, z +260 → +20)
	   +80 [A] HAIR FOLLICLE — capture point at the base of a giant hair
	       │   flanks around follicle mounds, crevice trenches
	  −180     SWEAT GLAND pool + coiled duct (landmark/cover)
	  −380 [B] BASEMENT MEMBRANE NODE — destructible core (breach to win the stage)
	   −Z  IMMUNE spawn (moves back here once A falls)

	Objectives: A capture → spawns move forward → B core breach.
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)

local SkinStage = {}

SkinStage.Name = "The Skin"

local SKIN = Color3.fromRGB(236, 168, 150)
local SKIN_DARK = Color3.fromRGB(196, 118, 108)
local SKIN_LIGHT = Color3.fromRGB(255, 205, 186)
local CREVICE = Color3.fromRGB(120, 52, 62)
local HAIR = Color3.fromRGB(78, 52, 38)
local CAPILLARY = Color3.fromRGB(220, 30, 50)
local SWEAT = Color3.fromRGB(120, 200, 255)
local MEMBRANE = Color3.fromRGB(176, 90, 220)

local HALF_WIDTH = 200
local Z_MIN, Z_MAX = -470, 470
local CELL = 40
local SURFACE_DEPTH = 24 -- skin plates are this thick; the pore tunnel floor is at -SURFACE_DEPTH

-- Grid cells that are left open for features: key "col,row".
local function key(col: number, row: number): string
	return `{col},{row}`
end

local function cellCenter(col: number, row: number): (number, number)
	return -HALF_WIDTH + CELL / 2 + col * CELL, Z_MIN + CELL / 2 + row * CELL
end

local function cellAt(x: number, z: number): (number, number)
	return math.floor((x + HALF_WIDTH) / CELL), math.floor((z - Z_MIN) / CELL)
end

function SkinStage.build(parent: Instance)
	local rng = Random.new(1701)
	local terrain = Instance.new("Folder")
	terrain.Name = "Surface"
	terrain.Parent = parent
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = parent

	local cols = math.floor(HALF_WIDTH * 2 / CELL) -- 10
	local rows = math.ceil((Z_MAX - Z_MIN) / CELL) -- 24, last row tucks under the back boundary

	-- Deep dermis slab under everything.
	MapKit.block(
		terrain,
		"Dermis",
		Vector3.new(HALF_WIDTH * 2 + 200, 20, Z_MAX - Z_MIN + 200),
		CFrame.new(0, -SURFACE_DEPTH - 10, 0),
		SKIN_DARK,
		Enum.Material.Sand
	)

	-- Pore tunnel: right lane column, rows covering z ≈ +20 .. +260.
	local tunnelCol = cellAt(120, 0)
	local entranceRow = select(2, cellAt(0, 270))
	local exitRow = select(2, cellAt(0, 10))
	local skip: { [string]: string } = {}
	for row = exitRow, entranceRow do
		skip[key(tunnelCol, row)] = if row == entranceRow or row == exitRow then "ramp" else "tunnel"
	end

	-- Follicle pit around objective A and sweat pool around the gland: lowered cells.
	local follicleCol, follicleRow = cellAt(0, 80)
	skip[key(follicleCol, follicleRow)] = "follicle"
	local follicleX, follicleZ = cellCenter(follicleCol, follicleRow)
	local follicleCenter = Vector3.new(follicleX, -3, follicleZ)
	local glandCol, glandRow = cellAt(-60, -180)
	skip[key(glandCol, glandRow)] = "pool"

	-- 1. Skin plates (keratinocytes): thick blocks with slightly varied tops and gaps (crevices).
	for col = 0, cols - 1 do
		for row = 0, rows - 1 do
			local x, z = cellCenter(col, row)
			local kind = skip[key(col, row)]
			if kind == nil then
				local top = rng:NextNumber(0, 2.2)
				-- Spawn rows stay flat for clean spawning.
				if row <= 1 or row >= rows - 2 then
					top = 0
				end
				local gap = rng:NextNumber(0.8, 2.2)
				local plate = MapKit.block(
					terrain,
					"SkinCell",
					Vector3.new(CELL - gap, SURFACE_DEPTH + top, CELL - gap),
					CFrame.new(x + rng:NextNumber(-0.6, 0.6), (top - SURFACE_DEPTH) / 2, z + rng:NextNumber(-0.6, 0.6))
						* CFrame.Angles(0, math.rad(rng:NextNumber(-2, 2)), 0),
					SKIN:Lerp(if rng:NextNumber() < 0.5 then SKIN_LIGHT else SKIN_DARK, rng:NextNumber(0, 0.45)),
					Enum.Material.Sand
				)
				plate:SetAttribute("Surface", "Skin")
				-- Occasional flaking: a loose, tilted scale on top = organic cover.
				if rng:NextNumber() < 0.22 and row > 1 and row < rows - 2 then
					local w = rng:NextNumber(10, 18)
					MapKit.block(
						props,
						"Flake",
						Vector3.new(w, rng:NextNumber(1.5, 3), w * rng:NextNumber(0.6, 1)),
						CFrame.new(x + rng:NextNumber(-8, 8), top + 1.2, z + rng:NextNumber(-8, 8))
							* CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), rng:NextNumber(0, math.pi), math.rad(rng:NextNumber(-12, 12))),
						SKIN_LIGHT,
						Enum.Material.SmoothPlastic
					)
				end
			elseif kind == "tunnel" then
				-- Tunnel roof slab (the floor players walk on above the tunnel).
				MapKit.block(terrain, "PoreRoof", Vector3.new(CELL, 3, CELL), CFrame.new(x, -1.5, z), SKIN, Enum.Material.Sand)
				-- Glowing pore lining rings inside the tunnel.
				for side = -1, 1, 2 do
					MapKit.block(
						props,
						"PoreLining",
						Vector3.new(0.6, SURFACE_DEPTH - 4, 3),
						CFrame.new(x + side * (CELL / 2 - 0.4), -SURFACE_DEPTH / 2 - 1.5, z),
						Color3.fromRGB(255, 120, 150),
						Enum.Material.Neon
					)
				end
				local lamp = MapKit.block(
					props,
					"PoreLight",
					Vector3.new(CELL - 6, 0.4, 2),
					CFrame.new(x, -3.4, z),
					Color3.fromRGB(255, 150, 170),
					Enum.Material.Neon
				)
				MapKit.light(lamp, Color3.fromRGB(255, 140, 160), 30, 1.5)
			elseif kind == "ramp" then
				-- Pore mouth: ramp from the tunnel floor up to the surface.
				local goingUpToward = if row == entranceRow then 1 else -1
				MapKit.ramp(
					terrain,
					"PoreMouth",
					Vector3.new(x, -SURFACE_DEPTH, z - goingUpToward * CELL / 2),
					Vector3.new(x, 0, z + goingUpToward * CELL / 2),
					CELL,
					SKIN_DARK,
					Enum.Material.Sand
				)
			end
		end
	end

	-- Tunnel side walls are formed by neighbouring plates; add a dark floor for contrast.
	do
		local _, zLow = cellCenter(tunnelCol, exitRow)
		local _, zHigh = cellCenter(tunnelCol, entranceRow)
		local x = cellCenter(tunnelCol, 0)
		MapKit.block(
			terrain,
			"PoreFloor",
			Vector3.new(CELL, 1, zHigh - zLow),
			CFrame.new(x, -SURFACE_DEPTH + 0.5, (zLow + zHigh) / 2),
			CREVICE,
			Enum.Material.Slate
		)
	end

	-- 2. Map boundary: giant skin folds (wrinkles) along both sides + invisible walls.
	for side = -1, 1, 2 do
		MapKit.tube(
			props,
			"SkinFold",
			Vector3.new(side * (HALF_WIDTH + 30), 10, Z_MIN - 40),
			Vector3.new(side * (HALF_WIDTH + 30), 10, Z_MAX + 40),
			90,
			SKIN_DARK,
			Enum.Material.Sand
		)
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

	-- 3. Giant hairs. Each rises from a follicle mound, slanted, 450 studs long.
	local function hair(base: Vector3, lean: Vector3, diameter: number)
		local top = base + (Vector3.yAxis + lean).Unit * 450
		MapKit.tube(props, "HairShaft", base - Vector3.new(0, 6, 0), top, diameter, HAIR, Enum.Material.Wood)
		-- Cuticle bands for detail.
		for i = 1, 6 do
			local p = base:Lerp(top, i / 9)
			MapKit.tube(props, "Cuticle", p, p + (top - base).Unit * 3, diameter + 1.5, HAIR:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Wood)
		end
		-- Follicle mound: ring of tissue lumps.
		for i = 0, 9 do
			local angle = i / 10 * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (diameter * 0.75 + 4)
			local lump = MapKit.ball(props, "FollicleMound", rng:NextNumber(10, 15), base + offset + Vector3.new(0, 1, 0), SKIN_DARK, Enum.Material.Sand)
			lump.CanCollide = true
		end
	end

	hair(follicleCenter, Vector3.new(0.15, 0, -0.25), 30) -- objective A follicle
	hair(Vector3.new(-165, 0, 400), Vector3.new(0.3, 0, 0.1), 22)
	hair(Vector3.new(150, 0, -260), Vector3.new(-0.25, 0, 0.2), 28)
	hair(Vector3.new(-150, 0, -330), Vector3.new(0.2, 0, -0.2), 24)
	hair(Vector3.new(60, 0, 380), Vector3.new(-0.2, 0, 0.3), 22)

	-- Follicle pit floor for objective A (lowered cell around the hair).
	do
		local x, z = cellCenter(follicleCol, follicleRow)
		MapKit.block(terrain, "FolliclePit", Vector3.new(CELL, SURFACE_DEPTH - 3, CELL), CFrame.new(x, -SURFACE_DEPTH / 2 - 1.5, z), CREVICE, Enum.Material.Sand)
		-- Steps out of the pit on all four sides.
		for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local edge = Vector3.new(x, -3, z) + dir * (CELL / 2 - 6)
			MapKit.ramp(terrain, "PitRamp", Vector3.new(x, -3, z) + dir * 6, edge + Vector3.new(0, 3, 0), 12, SKIN_DARK, Enum.Material.Sand)
		end
	end

	-- 4. Fallen hair bridge over the left lane: high ground with ramps at each end.
	do
		local a = Vector3.new(-120, 16, 300)
		local b = Vector3.new(-120, 16, -40)
		MapKit.tube(props, "FallenHair", a, b, 16, HAIR, Enum.Material.Wood).CanCollide = true
		-- Flat walkway on top so movement is clean.
		MapKit.block(props, "HairWalk", Vector3.new(8, 1, (a - b).Magnitude), CFrame.new((a + b) / 2 + Vector3.new(0, 8, 0)), HAIR:Lerp(SKIN_DARK, 0.3), Enum.Material.Wood)
		MapKit.ramp(terrain, "BridgeRampN", Vector3.new(-120, 0, 360), Vector3.new(-120, 24.5, 300), 10, SKIN_DARK, Enum.Material.Sand)
		MapKit.ramp(terrain, "BridgeRampS", Vector3.new(-120, 0, -100), Vector3.new(-120, 24.5, -40), 10, SKIN_DARK, Enum.Material.Sand)
		-- Mid-bridge drop points (mantle up from crates).
		for _, z in { 200, 80 } do
			MapKit.block(props, "TissueCrate", Vector3.new(10, 9, 10), CFrame.new(-104, 4.5, z), SKIN_DARK, Enum.Material.Sand)
			MapKit.block(props, "TissueCrate", Vector3.new(8, 17, 8), CFrame.new(-136, 8.5, z - 30), SKIN_DARK, Enum.Material.Sand)
			MapKit.climbVine(props, Vector3.new(-132, 0, z - 30), 17, Vector3.xAxis, 3, HAIR)
		end
	end

	-- 5. Capillary ridges: red vessels snaking across lanes, ~4 studs tall = vaultable cover.
	local function capillary(points: { Vector3 })
		for i = 1, #points - 1 do
			local tube = MapKit.tube(props, "Capillary", points[i], points[i + 1], 7, CAPILLARY, Enum.Material.Glass)
			tube.Transparency = 0.15
			MapKit.ball(props, "CapillaryJoint", 7, points[i + 1], CAPILLARY, Enum.Material.Glass)
		end
		-- Inner glow
		for i = 1, #points - 1 do
			local core = MapKit.tube(props, "CapillaryGlow", points[i], points[i + 1], 3, Color3.fromRGB(255, 80, 90), Enum.Material.Neon)
			core.CanCollide = false
			core.CanQuery = false
		end
	end
	capillary({ Vector3.new(-190, 0.5, 220), Vector3.new(-60, 0.5, 200), Vector3.new(20, 0.5, 230), Vector3.new(90, 0.5, 190) })
	capillary({ Vector3.new(-90, 0.5, -20), Vector3.new(-10, 0.5, -50), Vector3.new(70, 0.5, -30), Vector3.new(190, 0.5, -60) })
	capillary({ Vector3.new(-190, 0.5, -250), Vector3.new(-80, 0.5, -280), Vector3.new(40, 0.5, -250), Vector3.new(190, 0.5, -290) })

	-- 6. Sweat gland: a pool with a coiled duct rising out of it (landmark + cover).
	do
		local x, z = cellCenter(glandCol, glandRow)
		local center = Vector3.new(x, 0, z)
		MapKit.block(terrain, "PoolBasin", Vector3.new(CELL, SURFACE_DEPTH - 6, CELL), CFrame.new(x, -SURFACE_DEPTH / 2 - 3, z), CREVICE, Enum.Material.Sand)
		local water = MapKit.block(props, "Sweat", Vector3.new(CELL - 1, 3.5, CELL - 1), CFrame.new(x, -4.5, z), SWEAT, Enum.Material.Glass)
		water.Transparency = 0.45
		water.CanCollide = false
		water.CanQuery = false
		for _, dir in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			MapKit.ramp(terrain, "PoolRamp", center + Vector3.new(0, -6, 0) + dir * 4, center + dir * (CELL / 2 - 1), 10, SKIN_DARK, Enum.Material.Sand)
		end
		-- Coiled duct (helix) rising 70 studs.
		local previous: Vector3? = nil
		for i = 0, 28 do
			local t = i / 28
			local angle = t * math.pi * 6
			local point = center + Vector3.new(math.cos(angle) * 9, 4 + t * 70, math.sin(angle) * 9)
			if previous then
				local duct = MapKit.tube(props, "SweatDuct", previous, point, 5, SWEAT:Lerp(SKIN_LIGHT, 0.4), Enum.Material.Glass)
				duct.Transparency = 0.2
			end
			previous = point
		end
		local glow = MapKit.ball(props, "GlandGlow", 6, center + Vector3.new(0, 78, 0), SWEAT, Enum.Material.Neon)
		MapKit.light(glow, SWEAT, 60, 2)
	end

	-- 7. Mid-map cover clusters (keratin shards) so open lanes have fights, not sniper alleys.
	local clusters = {
		Vector3.new(30, 0, 300),
		Vector3.new(-40, 0, 160),
		Vector3.new(60, 0, 20),
		Vector3.new(-30, 0, -90),
		Vector3.new(40, 0, -250),
		Vector3.new(-90, 0, -320),
		Vector3.new(100, 0, -360),
	}
	for _, c in clusters do
		for _ = 1, 3 do
			local h = rng:NextNumber(5, 11)
			MapKit.block(
				props,
				"KeratinShard",
				Vector3.new(rng:NextNumber(3, 6), h, rng:NextNumber(8, 14)),
				CFrame.new(c + Vector3.new(rng:NextNumber(-14, 14), h / 2 + 1, rng:NextNumber(-14, 14)))
					* CFrame.Angles(0, rng:NextNumber(0, math.pi), math.rad(rng:NextNumber(-10, 10))),
				SKIN_LIGHT:Lerp(Color3.new(1, 1, 1), 0.3),
				Enum.Material.Marble
			)
		end
	end

	-- 8. Objective B: the Basement Membrane Node, guarded by membrane walls with gaps.
	local coreCenter = Vector3.new(0, 22, -380)
	local core = MapKit.ball(props, "MembraneNode", 30, coreCenter, MEMBRANE, Enum.Material.Neon)
	core.CanCollide = true
	core:SetAttribute("PulseScale", 0.04)
	CollectionService:AddTag(core, "Pulse")
	MapKit.light(core, MEMBRANE, 80, 3)
	MapKit.block(props, "NodePedestal", Vector3.new(26, 8, 26), CFrame.new(0, 4, -380), SKIN_DARK, Enum.Material.Sand)
	for _, x in { -150, -70, 70, 150 } do
		local wall = MapKit.block(props, "Membrane", Vector3.new(50, 26, 3), CFrame.new(x, 13, -330), MEMBRANE, Enum.Material.Glass)
		wall.Transparency = 0.5
	end
	-- Defender platforms overlooking the node.
	for _, x in { -60, 60 } do
		MapKit.block(props, "Overlook", Vector3.new(30, 14, 20), CFrame.new(x, 7, -420), SKIN_DARK, Enum.Material.Sand)
		MapKit.ramp(terrain, "OverlookRamp", Vector3.new(x, 0, -380), Vector3.new(x, 14, -410), 10, SKIN_DARK, Enum.Material.Sand)
	end

	-- 10. Level-design pass (docs/MAPS.md): a stratum ridge that splits the approach to A
	-- into three gates, defender keratin ledges overlooking A, and staggered flake walls
	-- so the open middle lane has cover every ~40 studs.
	do
		local RIDGE_Z = 140
		-- {x from, x to, height}. Open gates: left under the fallen hair (-150..-90), a
		-- narrow centre choke (-18..18), right over the pore tunnel (110..160). The 3.5-stud
		-- segments are vault notches.
		local segments = {
			{ -200, -150, 10 },
			{ -90, -66, 10 },
			{ -66, -54, 3.5 },
			{ -54, -18, 10 },
			{ 18, 54, 10 },
			{ 54, 66, 3.5 },
			{ 66, 110, 10 },
			{ 160, 200, 10 },
		}
		for _, seg in segments do
			local width, h = seg[2] - seg[1], seg[3]
			MapKit.block(
				props,
				if h < 5 then "RidgeNotch" else "StratumRidge",
				Vector3.new(width, h, 3),
				CFrame.new((seg[1] + seg[2]) / 2, h / 2, RIDGE_Z),
				if h < 5 then SKIN_LIGHT else SKIN_DARK,
				Enum.Material.Sand
			)
		end

		-- Defender high ground: keratin ledges either side of A, ramps from the Immune side,
		-- a parapet facing the attackers.
		for _, x in { -75, 95 } do
			local ledgeZ, h = 20, 10
			MapKit.block(props, "KeratinLedge", Vector3.new(26, h, 22), CFrame.new(x, h / 2, ledgeZ), SKIN_DARK, Enum.Material.Sand)
			MapKit.block(props, "LedgeParapet", Vector3.new(26, 3.5, 2), CFrame.new(x, h + 1.75, ledgeZ + 10), SKIN_LIGHT, Enum.Material.Sand)
			MapKit.ramp(terrain, "LedgeRamp", Vector3.new(x, 0, ledgeZ - 46), Vector3.new(x, h, ledgeZ - 11), 10, SKIN_DARK, Enum.Material.Sand)
		end

		-- Flake walls in the middle lane, staggered left/right (cover chain, not a corridor).
		local walls = {
			{ 40, 330 }, { -35, 270 }, { 35, 215 },
			{ 30, -110 }, { -30, -150 }, { 35, -215 },
		}
		for i, w in walls do
			local h = if i % 2 == 0 then 6 else 4
			MapKit.block(
				props,
				"FlakeWall",
				Vector3.new(16, h, 2.5),
				CFrame.new(w[1], h / 2, w[2]) * CFrame.Angles(0, math.rad(rng:NextNumber(-15, 15)), 0),
				SKIN_LIGHT:Lerp(Color3.new(1, 1, 1), 0.2),
				Enum.Material.Marble
			)
		end
	end

	-- 9. Floating skin flakes / dust in the air (life + scale).
	local dust = MapKit.part(props, {
		Name = "AirDust",
		Size = Vector3.new(HALF_WIDTH * 2, 1, Z_MAX - Z_MIN),
		CFrame = CFrame.new(0, 60, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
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

	-- Spawns
	local function row(z: number, team: string, faceZ: number): { CFrame }
		local list = {}
		for i = -3, 3 do
			local p = Vector3.new(i * 16, 1, z)
			table.insert(list, CFrame.lookAt(p, Vector3.new(p.X, 1, faceZ)))
		end
		return list
	end

	local spawns = {
		Pathogen = row(440, "Pathogen", 0),
		Immune = row(-60, "Immune", 400),
	}

	-- Ammo resupply near each spawn (initial and forward).
	MapKit.resupply(props, Vector3.new(70, 0, 440), "Pathogen")
	MapKit.resupply(props, Vector3.new(70, 0, 260), "Pathogen")
	MapKit.resupply(props, Vector3.new(70, 0, -60), "Immune")
	MapKit.resupply(props, Vector3.new(80, 0, -445), "Immune")

	local objectives: { any } = {
		{
			Id = "A",
			Name = "Hair Follicle",
			Kind = "Capture",
			Position = follicleCenter,
			Radius = 30,
			Height = 30,
			SpawnsAfter = {
				Pathogen = row(260, "Pathogen", -400),
				Immune = row(-445, "Immune", 0),
			},
		},
		{
			Id = "B",
			Name = "Basement Membrane Node",
			Kind = "Core",
			Position = Vector3.new(0, 0, -380),
			Radius = 34,
			Height = 40,
			Visual = core,
		},
	}

	-- Atmosphere: warm, hazy, slightly glowing.
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.32
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromRGB(255, 196, 190)
	atmosphere.Decay = Color3.fromRGB(190, 110, 120)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.4
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.6
	bloom.Size = 30
	bloom.Threshold = 1.6
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Saturation = 0.18
	grade.Contrast = 0.08
	grade.TintColor = Color3.fromRGB(255, 240, 236)

	return {
		Spawns = spawns,
		Objectives = objectives,
		-- Domination / Elimination modes
		ArenaSpawns = {
			Pathogen = row(440, "Pathogen", 0),
			Immune = row(-445, "Immune", 0),
		},
		ControlPoints = {
			{ Id = "A", Name = "Capillary Crossing", Position = Vector3.new(-60, 0, 210), Radius = 24 },
			{ Id = "B", Name = "Hair Follicle", Position = follicleCenter, Radius = 30 },
			{ Id = "C", Name = "Keratin Shards", Position = Vector3.new(40, 0, -250), Radius = 24 },
		},
		Lighting = {
			Ambient = Color3.fromRGB(110, 70, 72),
			OutdoorAmbient = Color3.fromRGB(170, 120, 118),
			ClockTime = 13.5,
			FogEnd = 1200,
			FogColor = Color3.fromRGB(255, 200, 190),
			Effects = { atmosphere, bloom, grade } :: { Instance },
		},
	}
end

return SkinStage
