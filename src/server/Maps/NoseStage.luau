--!strict
--[[
	NoseStage (ModuleScript, ServerScriptService.Server.Maps.NoseStage)
	Not auto-loaded. Stage 2 — THE NOSE, built entirely from code.

	A 280-stud-wide, 160-stud-tall nasal cavern, 880 studs long. Pathogens enter at
	the nostril (+Z) and push toward the sinus gateway (−Z).

	Routes:
	- Floor: mucosa with sticky mucus puddles (SpeedMultiplier 0.6) and swaying cilia fields.
	- High routes: two turbinate shelves along the walls (y 28 left, y 50 right).
	- Flank: the airflow tunnel behind the right wall, with wind and two openings.
	Choke points: two translucent mucus barrier walls with gaps.

	Objectives: A "Mucus Gland" capture (mid-cavern) → B "Olfactory Gateway" core.
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)

local NoseStage = {}

NoseStage.Name = "The Nose"

local MUCOSA = Color3.fromRGB(214, 96, 110)
local MUCOSA_DARK = Color3.fromRGB(150, 52, 70)
local MUCOSA_LIGHT = Color3.fromRGB(240, 150, 150)
local MUCUS = Color3.fromRGB(196, 230, 90)
local HAIR = Color3.fromRGB(60, 40, 32)
local CILIA = Color3.fromRGB(255, 190, 200)
local NERVE = Color3.fromRGB(255, 220, 90)

local HALF_WIDTH = 140
local CEILING = 160
local Z_MIN, Z_MAX = -450, 450

function NoseStage.build(parent: Instance)
	local rng = Random.new(2202)
	local shell = Instance.new("Folder")
	shell.Name = "Cavern"
	shell.Parent = parent
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = parent

	local length = Z_MAX - Z_MIN

	-- 1. Cavern shell: floor, ceiling, left wall, right wall (with two openings to the airflow tunnel).
	MapKit.block(shell, "Mucosa", Vector3.new(HALF_WIDTH * 2 + 120, 10, length + 40), CFrame.new(0, -5, 0), MUCOSA, Enum.Material.Sand)
	MapKit.block(shell, "Roof", Vector3.new(HALF_WIDTH * 2 + 120, 20, length + 40), CFrame.new(0, CEILING + 10, 0), MUCOSA_DARK, Enum.Material.Sand)
	MapKit.block(shell, "LeftWall", Vector3.new(20, CEILING, length + 40), CFrame.new(-HALF_WIDTH - 10, CEILING / 2, 0), MUCOSA_DARK, Enum.Material.Sand)

	local openings = { { 240, 280 }, { -220, -180 } } -- z ranges open into the airflow tunnel
	local segments = { { Z_MIN - 20, -220 }, { -180, 240 }, { 280, Z_MAX + 20 } }
	for _, seg in segments do
		local z0, z1 = seg[1], seg[2]
		MapKit.block(shell, "RightWall", Vector3.new(20, CEILING, z1 - z0), CFrame.new(HALF_WIDTH + 10, CEILING / 2, (z0 + z1) / 2), MUCOSA_DARK, Enum.Material.Sand)
	end
	for _, o in openings do
		-- Lintel above each opening.
		MapKit.block(shell, "Lintel", Vector3.new(20, CEILING - 30, o[2] - o[1]), CFrame.new(HALF_WIDTH + 10, 30 + (CEILING - 30) / 2, (o[1] + o[2]) / 2), MUCOSA_DARK, Enum.Material.Sand)
	end
	-- End caps
	MapKit.block(shell, "BackWall", Vector3.new(HALF_WIDTH * 2 + 120, CEILING, 20), CFrame.new(0, CEILING / 2, Z_MIN - 10), MUCOSA_DARK, Enum.Material.Sand)

	-- Nostril mouth at +Z: bright opening to the outside, blocked by an invisible wall.
	MapKit.part(parent, {
		Name = "Boundary",
		Size = Vector3.new(HALF_WIDTH * 2 + 120, CEILING + 40, 4),
		CFrame = CFrame.new(0, CEILING / 2, Z_MAX + 2),
		Transparency = 1,
	})
	local glow = MapKit.block(props, "NostrilLight", Vector3.new(HALF_WIDTH * 2, CEILING, 1), CFrame.new(0, CEILING / 2, Z_MAX + 6), Color3.fromRGB(255, 236, 220), Enum.Material.Neon)
	glow.CanCollide = false
	glow.CanQuery = false
	local sun = Instance.new("SurfaceLight")
	sun.Face = Enum.NormalId.Front -- -Z, into the cavern
	sun.Range = 60
	sun.Brightness = 3
	sun.Angle = 120
	sun.Color = Color3.fromRGB(255, 230, 210)
	sun.Parent = glow

	-- Organic wall/ceiling bulges.
	for _ = 1, 26 do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local d = rng:NextNumber(30, 70)
		MapKit.ball(
			shell,
			"Bulge",
			d,
			Vector3.new(side * (HALF_WIDTH + d * 0.2), rng:NextNumber(40, CEILING), rng:NextNumber(Z_MIN, Z_MAX)),
			MUCOSA:Lerp(MUCOSA_DARK, rng:NextNumber()),
			Enum.Material.Sand
		)
	end
	for _ = 1, 14 do
		local d = rng:NextNumber(30, 60)
		MapKit.ball(
			shell,
			"RoofBulge",
			d,
			Vector3.new(rng:NextNumber(-HALF_WIDTH, HALF_WIDTH), CEILING - d * 0.15, rng:NextNumber(Z_MIN, Z_MAX)),
			MUCOSA_DARK,
			Enum.Material.Sand
		)
	end

	-- 2. Nasal hair forest at the nostril (cover for the attackers' entry).
	for _ = 1, 28 do
		local x = rng:NextNumber(-HALF_WIDTH + 10, HALF_WIDTH - 10)
		local z = rng:NextNumber(300, 420)
		local base = Vector3.new(x, -2, z)
		local tip = base + Vector3.new(rng:NextNumber(-40, 40), rng:NextNumber(90, 130), rng:NextNumber(-70, -20))
		MapKit.tube(props, "NasalHair", base, tip, rng:NextNumber(5, 8), HAIR, Enum.Material.Wood)
	end

	-- 3. Turbinate shelves: elevated routes along both walls.
	local function shelf(x: number, y: number, width: number, zFrom: number, zTo: number)
		local len = math.abs(zTo - zFrom)
		local cz = (zFrom + zTo) / 2
		MapKit.block(props, "Turbinate", Vector3.new(width, 4, len), CFrame.new(x, y - 2, cz), MUCOSA_LIGHT, Enum.Material.Sand)
		-- Rounded underside.
		MapKit.tube(props, "TurbinateCurl", Vector3.new(x, y - 8, zFrom), Vector3.new(x, y - 8, zTo), width * 0.7, MUCOSA, Enum.Material.Sand)
		-- Low lip on the open edge for cover.
		local edge = x + (if x < 0 then width / 2 - 1 else -width / 2 + 1)
		for z = math.min(zFrom, zTo) + 20, math.max(zFrom, zTo) - 20, 50 do
			MapKit.block(props, "TurbinateLip", Vector3.new(2, 4, 24), CFrame.new(edge, y + 2, z), MUCOSA_DARK, Enum.Material.Sand)
		end
	end
	shelf(-HALF_WIDTH + 20, 28, 40, 250, -160)
	MapKit.ramp(props, "LeftShelfRamp", Vector3.new(-HALF_WIDTH + 20, 0, 320), Vector3.new(-HALF_WIDTH + 20, 28, 250), 16, MUCOSA_LIGHT, Enum.Material.Sand)
	MapKit.ramp(props, "LeftShelfRampBack", Vector3.new(-HALF_WIDTH + 20, 0, -230), Vector3.new(-HALF_WIDTH + 20, 28, -160), 16, MUCOSA_LIGHT, Enum.Material.Sand)
	shelf(HALF_WIDTH - 18, 50, 36, 150, -300)
	MapKit.ramp(props, "RightShelfRamp", Vector3.new(HALF_WIDTH - 18, 0, 230), Vector3.new(HALF_WIDTH - 18, 50, 150), 14, MUCOSA_LIGHT, Enum.Material.Sand)
	MapKit.ramp(props, "RightShelfRampBack", Vector3.new(HALF_WIDTH - 18, 0, -380), Vector3.new(HALF_WIDTH - 18, 50, -300), 14, MUCOSA_LIGHT, Enum.Material.Sand)
	-- Climbable cilia ropes on the shelf fronts (shortcuts up from the floor, between the lips).
	for _, z in { 35, -115 } do
		MapKit.climbVine(props, Vector3.new(-HALF_WIDTH + 40, 0, z), 28, Vector3.xAxis, 4, MUCOSA_DARK)
	end
	for _, z in { -5, -105 } do
		MapKit.climbVine(props, Vector3.new(HALF_WIDTH - 36, 0, z), 50, -Vector3.xAxis, 4, MUCOSA_DARK)
	end

	-- 4. Airflow tunnel behind the right wall.
	do
		local x = HALF_WIDTH + 45
		local z0, z1 = -230, 290
		MapKit.block(shell, "TunnelFloor", Vector3.new(50, 10, z1 - z0), CFrame.new(x, -5, (z0 + z1) / 2), MUCOSA_DARK, Enum.Material.Slate)
		MapKit.block(shell, "TunnelRoof", Vector3.new(50, 6, z1 - z0), CFrame.new(x, 33, (z0 + z1) / 2), MUCOSA_DARK, Enum.Material.Sand)
		MapKit.block(shell, "TunnelOuter", Vector3.new(10, 36, z1 - z0), CFrame.new(x + 25, 15, (z0 + z1) / 2), MUCOSA_DARK, Enum.Material.Sand)
		MapKit.block(shell, "TunnelCapN", Vector3.new(50, 36, 6), CFrame.new(x, 15, z1 + 3), MUCOSA_DARK, Enum.Material.Sand)
		MapKit.block(shell, "TunnelCapS", Vector3.new(50, 36, 6), CFrame.new(x, 15, z0 - 3), MUCOSA_DARK, Enum.Material.Sand)
		-- Ribs + wind streaks.
		for z = z0 + 20, z1 - 20, 40 do
			local rib = MapKit.block(props, "AirRib", Vector3.new(48, 1, 2), CFrame.new(x, 29, z), Color3.fromRGB(180, 230, 255), Enum.Material.Neon)
			rib.CanCollide = false
			MapKit.light(rib, Color3.fromRGB(170, 220, 255), 26, 1.2)
		end
		local wind = MapKit.part(props, {
			Name = "Wind",
			Size = Vector3.new(40, 24, z1 - z0),
			CFrame = CFrame.new(x, 14, (z0 + z1) / 2),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		})
		local emitter = Instance.new("ParticleEmitter")
		emitter.EmissionDirection = Enum.NormalId.Front
		emitter.Rate = 60
		emitter.Speed = NumberRange.new(60, 90)
		emitter.Lifetime = NumberRange.new(3, 5)
		emitter.Size = NumberSequence.new(0.4)
		emitter.Transparency = NumberSequence.new(0.5)
		emitter.Color = ColorSequence.new(Color3.fromRGB(220, 240, 255))
		emitter.Parent = wind
	end

	-- 5. Mucus barriers: translucent walls with gaps (choke points).
	local function barrier(z: number, gaps: { number })
		-- gaps: x centers of 24-stud openings. Spans only between the turbinate shelves
		-- (x -100..104) so the shelves and the floor beneath them stay open flanks.
		local edges = { -100 }
		for _, gx in gaps do
			table.insert(edges, gx - 12)
			table.insert(edges, gx + 12)
		end
		table.insert(edges, 104)
		for i = 1, #edges, 2 do
			local a, b = edges[i], edges[i + 1]
			if b - a > 1 then
				local wall = MapKit.block(props, "MucusBarrier", Vector3.new(b - a, 40, 6), CFrame.new((a + b) / 2, 20, z), MUCUS, Enum.Material.Glass)
				wall.Transparency = 0.35
				wall:SetAttribute("PulseScale", 0.015)
				CollectionService:AddTag(wall, "Pulse")
			end
		end
	end
	barrier(190, { -45, 55 })
	barrier(-130, { -10, 70 })

	-- 6. Mucus puddles (slow) and cilia fields (sway).
	for _ = 1, 16 do
		local w = rng:NextNumber(20, 40)
		local puddle = MapKit.block(
			props,
			"MucusPuddle",
			Vector3.new(w, 0.6, w * rng:NextNumber(0.6, 1.2)),
			CFrame.new(rng:NextNumber(-HALF_WIDTH + 20, HALF_WIDTH - 20), 0.3, rng:NextNumber(Z_MIN + 40, 280)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			MUCUS,
			Enum.Material.Glass
		)
		puddle.Transparency = 0.25
		puddle:SetAttribute("SpeedMultiplier", 0.6)
	end

	local function ciliaField(center: Vector3, radius: number, count: number)
		for _ = 1, count do
			local angle = rng:NextNumber(0, math.pi * 2)
			local r = math.sqrt(rng:NextNumber()) * radius
			local height = rng:NextNumber(8, 14)
			local cilium = MapKit.part(props, {
				Name = "Cilium",
				Size = Vector3.new(0.9, height, 0.9),
				CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * r, height / 2, math.sin(angle) * r)),
				Color = CILIA,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			})
			cilium:SetAttribute("SwayAngle", rng:NextNumber(10, 18))
			cilium:SetAttribute("SwaySpeed", rng:NextNumber(0.8, 1.3))
			CollectionService:AddTag(cilium, "Sway")
		end
	end
	ciliaField(Vector3.new(-30, 0, 250), 40, 60)
	ciliaField(Vector3.new(40, 0, -40), 45, 70)
	ciliaField(Vector3.new(-60, 0, -280), 40, 60)

	-- 7. Cover: mucosa folds and lumps along the floor.
	for _ = 1, 22 do
		local h = rng:NextNumber(5, 12)
		MapKit.block(
			props,
			"MucosaFold",
			Vector3.new(rng:NextNumber(8, 18), h, rng:NextNumber(4, 7)),
			CFrame.new(rng:NextNumber(-HALF_WIDTH + 50, HALF_WIDTH - 50), h / 2, rng:NextNumber(Z_MIN + 60, 300)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			MUCOSA_LIGHT,
			Enum.Material.Sand
		)
	end
	for _ = 1, 10 do
		local lump = MapKit.ball(
			props,
			"TissueLump",
			rng:NextNumber(10, 18),
			Vector3.new(rng:NextNumber(-HALF_WIDTH + 40, HALF_WIDTH - 40), 2, rng:NextNumber(Z_MIN + 80, 280)),
			MUCOSA,
			Enum.Material.Sand
		)
		lump:SetAttribute("PulseScale", 0.03)
		CollectionService:AddTag(lump, "Pulse")
	end

	-- 8. Objective A: Mucus Gland on a low mound.
	local glandPos = Vector3.new(0, 0, 40)
	MapKit.block(props, "GlandMound", Vector3.new(50, 3, 50), CFrame.new(glandPos + Vector3.new(0, 1.5, 0)), MUCOSA_LIGHT, Enum.Material.Sand)
	local gland = MapKit.ball(props, "MucusGland", 22, glandPos + Vector3.new(0, 12, 0), MUCUS, Enum.Material.Glass)
	gland.Transparency = 0.2
	gland:SetAttribute("PulseScale", 0.08)
	CollectionService:AddTag(gland, "Pulse")
	MapKit.light(gland, MUCUS, 50, 2)

	-- 9. Objective B: Olfactory Gateway node.
	local coreCenter = Vector3.new(0, 34, -370)
	MapKit.tube(props, "NerveStalk", Vector3.new(0, 0, -370), coreCenter, 10, NERVE:Lerp(MUCOSA_DARK, 0.5), Enum.Material.SmoothPlastic)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		MapKit.tube(props, "NerveFiber", coreCenter, coreCenter + Vector3.new(math.cos(a) * 60, 80, math.sin(a) * 30 - 30), 4, NERVE, Enum.Material.Neon).CanCollide = false
	end
	local core = MapKit.ball(props, "OlfactoryGateway", 26, coreCenter, NERVE, Enum.Material.Neon)
	core:SetAttribute("PulseScale", 0.05)
	CollectionService:AddTag(core, "Pulse")
	MapKit.light(core, NERVE, 90, 3)
	-- Defender cover around the gateway.
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + 0.3
		MapKit.block(props, "GatewayRib", Vector3.new(10, 10, 4), CFrame.new(math.cos(a) * 40, 5, -370 + math.sin(a) * 40) * CFrame.Angles(0, -a, 0), MUCOSA_DARK, Enum.Material.Sand)
	end

	-- 10. Level-design pass (docs/MAPS.md): a septum bridge links the two turbinate shelves
	-- behind A (defender high ground that sees the gland and both shelf lanes), and a row of
	-- low mucosa ridges in front of A breaks the long sightline down the middle lane.
	do
		local z = -60
		local a, b = Vector3.new(-HALF_WIDTH + 40, 28, z), Vector3.new(HALF_WIDTH - 36, 50, z)
		MapKit.plank(props, "SeptumBridge", a - Vector3.new(0, 1, 0), b - Vector3.new(0, 1, 0), 10, 2, MUCOSA_DARK, Enum.Material.Sand)
		for _, side in { -1, 1 } do
			local offset = Vector3.new(0, 1.5, side * 4.6)
			MapKit.plank(props, "SeptumRail", a + offset, b + offset, 0.8, 3, MUCOSA_LIGHT, Enum.Material.Sand)
		end
		-- Septal cartilage pillars (also floor cover), clear of the Immune spawn row at x ±42.
		for _, t in { 0.2, 0.8 } do
			local p = a:Lerp(b, t)
			MapKit.tube(props, "SeptumPillar", Vector3.new(p.X, 0, z), Vector3.new(p.X, p.Y - 2, z), 8, MUCOSA, Enum.Material.Sand).CanCollide = true
		end
		for _, x in { -60, 0, 60 } do
			MapKit.block(props, "MucosaRidge", Vector3.new(22, 4, 3), CFrame.new(x, 2, 110), MUCOSA_DARK, Enum.Material.Sand)
		end
	end

	-- Spawns
	local function row(z: number, faceZ: number): { CFrame }
		local list = {}
		for i = -3, 3 do
			local p = Vector3.new(i * 14, 1, z)
			table.insert(list, CFrame.lookAt(p, Vector3.new(p.X, 1, faceZ)))
		end
		return list
	end

	-- Ammo resupply near each spawn (initial and forward).
	MapKit.resupply(props, Vector3.new(60, 0, 430), "Pathogen")
	MapKit.resupply(props, Vector3.new(60, 0, 170), "Pathogen")
	MapKit.resupply(props, Vector3.new(60, 0, -60), "Immune")
	MapKit.resupply(props, Vector3.new(60, 0, -430), "Immune")

	local objectives: { any } = {
		{
			Id = "A",
			Name = "Mucus Gland",
			Kind = "Capture",
			Position = glandPos,
			Radius = 32,
			Height = 30,
			SpawnsAfter = {
				Pathogen = row(170, -400),
				Immune = row(-430, 0),
			},
		},
		{
			Id = "B",
			Name = "Olfactory Gateway",
			Kind = "Core",
			Position = Vector3.new(0, 0, -370),
			Radius = 36,
			Height = 50,
			Visual = core,
		},
	}

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.42
	atmosphere.Color = Color3.fromRGB(200, 110, 120)
	atmosphere.Decay = Color3.fromRGB(110, 40, 60)
	atmosphere.Haze = 2
	atmosphere.Glare = 0
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.8
	bloom.Size = 36
	bloom.Threshold = 1.4
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Saturation = 0.2
	grade.Contrast = 0.12
	grade.TintColor = Color3.fromRGB(255, 228, 228)

	return {
		Spawns = {
			Pathogen = row(430, 0),
			Immune = row(-60, 400),
		},
		Objectives = objectives,
		ArenaSpawns = {
			Pathogen = row(430, 0),
			Immune = row(-430, 0),
		},
		ControlPoints = {
			{ Id = "A", Name = "Cilia Field", Position = Vector3.new(-30, 0, 250), Radius = 26 },
			{ Id = "B", Name = "Mucus Gland", Position = glandPos, Radius = 30 },
			{ Id = "C", Name = "Deep Cilia", Position = Vector3.new(-60, 0, -280), Radius = 26 },
		},
		Lighting = {
			Ambient = Color3.fromRGB(120, 64, 70),
			OutdoorAmbient = Color3.fromRGB(90, 46, 54),
			ClockTime = 12,
			FogEnd = 900,
			FogColor = Color3.fromRGB(140, 60, 74),
			Effects = { atmosphere, bloom, grade } :: { Instance },
		},
	}
end

return NoseStage
