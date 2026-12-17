--!strict
--[[
	BrainStage (ModuleScript, ServerScriptService.Server.Maps.BrainStage)
	Not auto-loaded. Arena map — THE BRAIN (was Stage 3; see D19). Ground = smooth Terrain (TerrainKit), props = parts.

	A 360 × 900 stud neural field. Neurons read as an electrical power grid:
	- Gyri: two huge rounded ridges along Z split the floor into three lanes.
	- Glial towers: platforms 45 studs up, linked by walkable myelinated AXON
	  BRIDGES (the "power lines"), with glowing impulses racing along them.
	- Neuron somas with branching dendrites as landmarks; blood vessels along the edges.

	Objectives: A "Synaptic Cleft" capture (mid-map) → B "Neural Core" core.
	Destroying the Neural Core ends the match: the host falls (defeat cinematic).
]]

local CollectionService = game:GetService("CollectionService")

local MapKit = require(script.Parent.MapKit)
local TerrainKit = require(script.Parent.TerrainKit)

local BrainStage = {}

BrainStage.Name = "The Brain"

local TISSUE = Color3.fromRGB(196, 150, 170)
local TISSUE_DARK = Color3.fromRGB(120, 86, 116)
local WHITE_MATTER = Color3.fromRGB(230, 214, 226)
local MYELIN = Color3.fromRGB(240, 236, 250)
local IMPULSE = Color3.fromRGB(120, 220, 255)
local SOMA = Color3.fromRGB(150, 110, 230)
local VESSEL = Color3.fromRGB(190, 30, 60)
local CORE = Color3.fromRGB(110, 200, 255)

local HALF_WIDTH = 180
local Z_MIN, Z_MAX = -450, 450
local DECK = 45 -- height of glial tower platforms / axon bridges

function BrainStage.build(parent: Instance)
	local rng = Random.new(3303)
	local ground = Instance.new("Folder")
	ground.Name = "Ground"
	ground.Parent = parent
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = parent

	local length = Z_MAX - Z_MIN

	-- 1. Floor, boundaries, edge vessels.
	-- Cortex: one continuous sculpted surface (smooth Terrain) with fine sulci grooves,
	-- the two lane gyri and the edge gyri (previously parts with hard seams).
	do
		local noise = math.noise
		local sculpt = TerrainKit.new(function(x: number, y: number, z: number): (number, Enum.Material)
			-- Shallow sulci: thin winding grooves (ridged noise), deeper near the map edges.
			local ridge = 1 - math.abs(noise(x * 0.018, z * 0.018, 3.3))
			local edge = math.clamp((math.abs(x) - 110) / 60, 0, 1)
			local groove = math.max(0, ridge - 0.9) * 10 * (0.6 + edge)
			local h = noise(x * 0.01, z * 0.01, 7.7) * 1.2 - groove
			local mat = if groove > 0.3 then Enum.Material.Mud else Enum.Material.Sand
			return y - h, mat
		end)
		for side = -1, 1, 2 do
			sculpt:add(
				TerrainKit.noisy(
					TerrainKit.capsule(
						Vector3.new(side * (HALF_WIDTH + 30), 0, Z_MIN - 40),
						Vector3.new(side * (HALF_WIDTH + 30), 0, Z_MAX + 40),
						40
					),
					3,
					0.03,
					side + 2
				),
				Enum.Material.Ground,
				10
			)
		end
		for _, x in { -60, 60 } do
			local breaks = { { -260, -220 }, { -20, 20 }, { 220, 260 } }
			local start = Z_MIN + 60
			for _, b in breaks do
				sculpt:add(
					TerrainKit.capsule(Vector3.new(x, 2, start), Vector3.new(x, 2, b[1]), 17),
					Enum.Material.Ground,
					6
				)
				start = b[2]
			end
			sculpt:add(
				TerrainKit.capsule(Vector3.new(x, 2, start), Vector3.new(x, 2, Z_MAX - 60), 17),
				Enum.Material.Ground,
				6
			)
		end
		local stats = sculpt:write(
			workspace.Terrain,
			Vector3.new(-HALF_WIDTH - 90, -24, Z_MIN - 70),
			Vector3.new(HALF_WIDTH + 90, 48, Z_MAX + 70),
			{ Shell = 12 }
		)
		print(`[BrainStage] terrain: {stats.Written} chunks, {string.format("%.2f", stats.Seconds)} s`)
	end
	for side = -1, 1, 2 do
		MapKit.part(
			parent,
			{
				Name = "Boundary",
				Size = Vector3.new(4, 400, length + 80),
				CFrame = CFrame.new(side * (HALF_WIDTH + 2), 190, 0),
				Transparency = 1,
			}
		)
		local vessel = MapKit.tube(
			props,
			"BloodVessel",
			Vector3.new(side * (HALF_WIDTH - 6), 70, Z_MIN - 40),
			Vector3.new(side * (HALF_WIDTH - 6), 90, Z_MAX + 40),
			18,
			VESSEL,
			Enum.Material.Glass
		)
		vessel.Transparency = 0.2
		vessel.CanCollide = false
		-- Red blood cells flowing inside the vessel.
		for i = 1, 10 do
			local cell = MapKit.part(props, {
				Name = "RedBloodCell",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(3, 12, 12),
				CFrame = CFrame.lookAt(
					Vector3.new(side * (HALF_WIDTH - 6), 80, Z_MIN + i * 90),
					Vector3.new(side * (HALF_WIDTH - 6), 80, Z_MIN + i * 90 + side)
				),
				Color = Color3.fromRGB(220, 40, 50),
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			})
			cell:SetAttribute("FlowDistance", 90)
			cell:SetAttribute("FlowSpeed", 25)
			CollectionService:AddTag(cell, "Flow")
		end
	end
	for _, z in { Z_MIN - 2, Z_MAX + 2 } do
		MapKit.part(
			parent,
			{
				Name = "Boundary",
				Size = Vector3.new(HALF_WIDTH * 2 + 80, 400, 4),
				CFrame = CFrame.new(0, 190, z),
				Transparency = 1,
			}
		)
	end

	-- 2. Gyri: sculpted into the terrain above (two lane ridges with crossing breaks).

	-- 3. Glial towers + axon bridges (the power grid).
	local towers: { [string]: Vector3 } = {
		NW = Vector3.new(-120, DECK, 300),
		NE = Vector3.new(120, DECK, 300),
		W = Vector3.new(-120, DECK, 40),
		E = Vector3.new(120, DECK, 40),
		SW = Vector3.new(-120, DECK, -230),
		SE = Vector3.new(120, DECK, -230),
	}
	for name, top in towers do
		MapKit.rounded(
			props,
			`GlialTower{name}`,
			Vector3.new(14, DECK, 14),
			CFrame.new(top.X, DECK / 2, top.Z),
			TISSUE_DARK,
			Enum.Material.Sand,
			1.5
		)
		MapKit.rounded(
			props,
			`GlialDeck{name}`,
			Vector3.new(30, 3, 30),
			CFrame.new(top - Vector3.new(0, 1.5, 0)),
			WHITE_MATTER,
			Enum.Material.SmoothPlastic,
			1.2
		)
		-- Astrocyte feet: splayed supports.
		for i = 0, 3 do
			local a = i / 4 * math.pi * 2 + math.pi / 4
			MapKit.tube(
				props,
				"AstrocyteFoot",
				top - Vector3.new(0, 4, 0),
				Vector3.new(top.X + math.cos(a) * 22, 0, top.Z + math.sin(a) * 22),
				4,
				WHITE_MATTER,
				Enum.Material.SmoothPlastic
			).CanCollide =
				false
		end
		-- Waist-high rail stubs for cover on the deck corners.
		for _, c in { Vector3.new(-12, 0, -12), Vector3.new(12, 0, 12) } do
			MapKit.rounded(
				props,
				"DeckCover",
				Vector3.new(6, 4, 6),
				CFrame.new(top + c + Vector3.new(0, 2, 0)),
				TISSUE_DARK,
				Enum.Material.Sand,
				1
			)
		end
		-- Ramp up to each deck (from the outer side, toward the boundary).
		local outward = if top.X < 0 then -1 else 1
		local rampTop = Vector3.new(top.X, DECK, top.Z + 15 * (if top.Z > 0 then 1 else -1))
		local rampBottom = rampTop + Vector3.new(0, -DECK, 95 * (if top.Z > 0 then 1 else -1))
		local _ = outward
		MapKit.ramp(
			props,
			"DeckRamp",
			rampBottom,
			rampTop,
			10,
			WHITE_MATTER:Lerp(TISSUE, 0.4),
			Enum.Material.SmoothPlastic
		)
		-- Climbable dendrite tendril hanging from the inner edge of the deck (fast way up from the lane).
		local inward = if top.X < 0 then 1 else -1
		MapKit.climbVine(
			props,
			Vector3.new(top.X + inward * 15, 0, top.Z),
			DECK,
			Vector3.new(inward, 0, 0),
			4,
			SOMA:Lerp(MYELIN, 0.4)
		)
	end

	local function axon(a: Vector3, b: Vector3)
		local dir = (b - a).Unit
		local len = (b - a).Magnitude
		-- Walkway (thin flat top) + myelin sheath segments + glowing nodes of Ranvier.
		local mid = (a + b) / 2
		MapKit.part(props, {
			Name = "AxonWalk",
			Size = Vector3.new(8, 1, len),
			CFrame = CFrame.lookAt(mid - Vector3.new(0, 0.5, 0), mid - Vector3.new(0, 0.5, 0) + dir),
			Color = MYELIN,
			Material = Enum.Material.SmoothPlastic,
		})
		local segment = 18
		local gap = 4
		local d = gap
		while d + segment < len do
			local p0 = a + dir * d - Vector3.new(0, 5, 0)
			local p1 = a + dir * (d + segment) - Vector3.new(0, 5, 0)
			local sheath = MapKit.tube(props, "Myelin", p0, p1, 10, MYELIN, Enum.Material.SmoothPlastic)
			sheath.CanCollide = false
			local node = MapKit.tube(props, "NodeOfRanvier", p1, p1 + dir * gap, 6, IMPULSE, Enum.Material.Neon)
			node.CanCollide = false
			node.CanQuery = false
			d += segment + gap
		end
		-- Impulses racing along the axon.
		for i = 1, 3 do
			local spark = MapKit.part(props, {
				Name = "Impulse",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 5,
				CFrame = CFrame.lookAt(mid - Vector3.new(0, 5, 0), mid - Vector3.new(0, 5, 0) + dir),
				Color = IMPULSE,
				Material = Enum.Material.Neon,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			})
			spark:SetAttribute("FlowDistance", len)
			spark:SetAttribute("FlowSpeed", 80 + i * 15)
			CollectionService:AddTag(spark, "Flow")
			if i == 1 then
				MapKit.light(spark, IMPULSE, 24, 2)
			end
		end
	end
	-- North-south lines along each side, and cross lines (bridges over the lanes).
	axon(towers.NW + Vector3.new(0, 0, -15), towers.W + Vector3.new(0, 0, 15))
	axon(towers.W + Vector3.new(0, 0, -15), towers.SW + Vector3.new(0, 0, 15))
	axon(towers.NE + Vector3.new(0, 0, -15), towers.E + Vector3.new(0, 0, 15))
	axon(towers.E + Vector3.new(0, 0, -15), towers.SE + Vector3.new(0, 0, 15))
	axon(towers.W + Vector3.new(15, 0, 0), towers.E + Vector3.new(-15, 0, 0))
	axon(towers.NW + Vector3.new(15, 0, 0), towers.NE + Vector3.new(-15, 0, 0))

	-- 4. Neuron somas with dendrite trees (landmarks; the trees don't collide).
	local function neuron(center: Vector3, radius: number)
		local soma = MapKit.ball(props, "Soma", radius * 2, center, SOMA, Enum.Material.Glass)
		soma.Transparency = 0.15
		soma:SetAttribute("PulseScale", 0.04)
		CollectionService:AddTag(soma, "Pulse")
		MapKit.ball(props, "Nucleus", radius * 0.9, center, Color3.fromRGB(80, 40, 150), Enum.Material.Neon).CanCollide =
			false
		for i = 1, 7 do
			local a = i / 7 * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local out = Vector3.new(math.cos(a), rng:NextNumber(0.2, 0.9), math.sin(a)).Unit
			local mid = center + out * (radius + rng:NextNumber(25, 40))
			local branch = MapKit.tube(
				props,
				"Dendrite",
				center + out * radius * 0.8,
				mid,
				3.5,
				SOMA:Lerp(MYELIN, 0.3),
				Enum.Material.SmoothPlastic
			)
			branch.CanCollide = false
			branch.CanQuery = false
			for _ = 1, 2 do
				local tip = mid
					+ (out + Vector3.new(
							rng:NextNumber(-0.6, 0.6),
							rng:NextNumber(0, 0.6),
							rng:NextNumber(-0.6, 0.6)
						)).Unit
						* rng:NextNumber(15, 25)
				local twig =
					MapKit.tube(props, "Dendrite", mid, tip, 1.8, SOMA:Lerp(MYELIN, 0.5), Enum.Material.SmoothPlastic)
				twig.CanCollide = false
				twig.CanQuery = false
			end
		end
	end
	neuron(Vector3.new(0, 70, 330), 14)
	neuron(Vector3.new(-150, 95, -60), 12)
	neuron(Vector3.new(150, 100, 150), 12)
	neuron(Vector3.new(0, 90, -150), 13)

	-- 5. Ground cover: white-matter nodules and fallen axon fragments.
	for _ = 1, 26 do
		local lane = ({ -120, 0, 120 })[rng:NextInteger(1, 3)]
		local z = rng:NextNumber(Z_MIN + 80, Z_MAX - 80)
		if math.abs(z - 40) > 40 and math.abs(z + 380) > 60 then
			if rng:NextNumber() < 0.5 then
				local h = rng:NextNumber(5, 10)
				MapKit.rounded(
					props,
					"Nodule",
					Vector3.new(rng:NextNumber(8, 14), h, rng:NextNumber(5, 9)),
					CFrame.new(lane + rng:NextNumber(-30, 30), h / 2, z)
						* CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
					WHITE_MATTER,
					Enum.Material.Marble,
					1.5
				)
			else
				local a = Vector3.new(lane + rng:NextNumber(-30, 30), 3, z)
				local frag = MapKit.tube(
					props,
					"AxonFragment",
					a,
					a + Vector3.new(rng:NextNumber(-20, 20), 0, rng:NextNumber(-20, 20)),
					7,
					MYELIN,
					Enum.Material.SmoothPlastic
				)
				frag.CanCollide = true
			end
		end
	end

	-- 5b. Level-design pass (docs/MAPS.md): a fixed cover chain down the middle lane
	-- (alternating sides so it never forms a corridor) and a walkable gyrus ridgeline on each
	-- side of the core that gives the defenders high ground over the final approach.
	for i, z in { 240, 200, 120, -110, -160, -300 } do
		local x = if i % 2 == 0 then 18 else -18
		MapKit.rounded(
			props,
			"Nodule",
			Vector3.new(14, 6, 7),
			CFrame.new(x, 3, z) * CFrame.Angles(0, math.rad(if i % 2 == 0 then 12 else -12), 0),
			WHITE_MATTER,
			Enum.Material.Marble,
			1.5
		)
	end
	-- Gyrus ridgeline: a walkway on top of the last gyrus segments (z -390 .. -260, top y 19),
	-- reached by a ramp from behind the core, with a parapet facing the attackers.
	for _, x in { -60, 60 } do
		local h = 19
		MapKit.rounded(
			props,
			"GyrusWalk",
			Vector3.new(12, 1, 128),
			CFrame.new(x, h - 0.5, -326),
			TISSUE_DARK,
			Enum.Material.Sand,
			0.45
		)
		MapKit.rounded(
			props,
			"GyrusParapet",
			Vector3.new(12, 3.5, 1.5),
			CFrame.new(x, h + 1.75, -263),
			WHITE_MATTER,
			Enum.Material.Marble,
			0.7
		)
		MapKit.ramp(
			ground,
			"GyrusRamp",
			Vector3.new(x, 0, -440),
			Vector3.new(x, h, -390),
			10,
			TISSUE_DARK,
			Enum.Material.Sand
		)
	end

	-- 6. Objective A: Synaptic Cleft (presynaptic bulb above, receptor bed below, neurotransmitter haze).
	local cleft = Vector3.new(0, 0, 40)
	MapKit.rounded(
		props,
		"ReceptorBed",
		Vector3.new(56, 2, 56),
		CFrame.new(cleft + Vector3.new(0, 1, 0)),
		SOMA:Lerp(TISSUE, 0.5),
		Enum.Material.SmoothPlastic,
		0.9
	)
	local bulb = MapKit.ball(props, "PresynapticBulb", 30, cleft + Vector3.new(0, 42, 0), SOMA, Enum.Material.Glass)
	bulb.Transparency = 0.2
	bulb.CanCollide = false
	MapKit.tube(
		props,
		"BulbAxon",
		cleft + Vector3.new(0, 55, 0),
		cleft + Vector3.new(0, 140, -60),
		8,
		MYELIN,
		Enum.Material.SmoothPlastic
	).CanCollide =
		false
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local receptor = MapKit.block(
			props,
			"Receptor",
			Vector3.new(4, 7, 4),
			CFrame.new(cleft + Vector3.new(math.cos(a) * 18, 5.5, math.sin(a) * 18)),
			IMPULSE,
			Enum.Material.Neon
		)
		receptor:SetAttribute("PulseScale", 0.1)
		CollectionService:AddTag(receptor, "Pulse")
	end
	local haze = MapKit.part(
		props,
		{
			Name = "Neurotransmitters",
			Size = Vector3.new(30, 30, 30),
			CFrame = CFrame.new(cleft + Vector3.new(0, 22, 0)),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		}
	)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 30
	emitter.Lifetime = NumberRange.new(2, 3)
	emitter.Speed = NumberRange.new(2, 6)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new(0.8)
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(IMPULSE)
	emitter.Parent = haze

	-- 7. Objective B: the Neural Core.
	local coreCenter = Vector3.new(0, 30, -380)
	MapKit.rounded(
		props,
		"CorePlinth",
		Vector3.new(40, 8, 40),
		CFrame.new(0, 4, -380),
		TISSUE_DARK,
		Enum.Material.Sand,
		2
	)
	local core = MapKit.ball(props, "NeuralCore", 36, coreCenter, CORE, Enum.Material.Neon)
	core:SetAttribute("PulseScale", 0.06)
	core:SetAttribute("PulseSpeed", 1.4)
	CollectionService:AddTag(core, "Pulse")
	MapKit.light(core, CORE, 120, 4)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local arcEnd = coreCenter + Vector3.new(math.cos(a) * 70, rng:NextNumber(20, 70), math.sin(a) * 50)
		MapKit.tube(props, "CoreArc", coreCenter, arcEnd, 2, IMPULSE, Enum.Material.Neon).CanCollide = false
	end
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + 0.25
		MapKit.rounded(
			props,
			"CoreShield",
			Vector3.new(14, 12, 4),
			CFrame.new(math.cos(a) * 46, 6, -380 + math.sin(a) * 46) * CFrame.Angles(0, -a + math.pi / 2, 0),
			WHITE_MATTER,
			Enum.Material.Marble,
			1.5
		)
	end

	local function row(z: number, faceZ: number): { CFrame }
		local list = {}
		for i = -3, 3 do
			local p = Vector3.new(i * 14, 1, z)
			table.insert(list, CFrame.lookAt(p, Vector3.new(p.X, 1, faceZ)))
		end
		return list
	end

	-- Ammo resupply near each spawn (initial and forward).
	MapKit.resupply(props, Vector3.new(60, 0, 435), "Pathogen")
	MapKit.resupply(props, Vector3.new(60, 0, 170), "Pathogen")
	MapKit.resupply(props, Vector3.new(60, 0, -60), "Immune")
	MapKit.resupply(props, Vector3.new(60, 0, -435), "Immune")

	local objectives: { any } = {
		{
			Id = "A",
			Name = "Synaptic Cleft",
			Kind = "Capture",
			Position = cleft,
			Radius = 30,
			Height = 34,
			SpawnsAfter = {
				Pathogen = row(170, -400),
				Immune = row(-435, 0),
			},
		},
		{
			Id = "B",
			Name = "Neural Core",
			Kind = "Core",
			Position = Vector3.new(0, 0, -380),
			Radius = 38,
			Height = 60,
			Visual = core,
		},
	}

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.38
	atmosphere.Color = Color3.fromRGB(130, 110, 200)
	atmosphere.Decay = Color3.fromRGB(50, 30, 90)
	atmosphere.Haze = 1.8
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 1
	bloom.Size = 40
	bloom.Threshold = 1.2
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Saturation = 0.25
	grade.Contrast = 0.15
	grade.TintColor = Color3.fromRGB(235, 230, 255)

	return {
		Spawns = {
			Pathogen = row(435, 0),
			Immune = row(-60, 400),
		},
		Objectives = objectives,
		ArenaSpawns = {
			Pathogen = row(435, 0),
			Immune = row(-435, 0),
		},
		ControlPoints = {
			{ Id = "A", Name = "Soma Grove", Position = Vector3.new(0, 0, 280), Radius = 26 },
			{ Id = "B", Name = "Synaptic Cleft", Position = cleft, Radius = 30 },
			{ Id = "C", Name = "Lower Cortex", Position = Vector3.new(0, 0, -230), Radius = 26 },
		},
		Look = "Brain",
		Lighting = {
			Ambient = Color3.fromRGB(80, 66, 120),
			OutdoorAmbient = Color3.fromRGB(70, 60, 110),
			ClockTime = 0,
			FogEnd = 1000,
			FogColor = Color3.fromRGB(50, 36, 90),
			Effects = { atmosphere, bloom, grade } :: { Instance },
		},
	}
end

return BrainStage
