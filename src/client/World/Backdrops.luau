--!strict
--[[
	Backdrops (ModuleScript, StarterPlayerScripts.Client.World.Backdrops)
	Not auto-loaded. Builders for the client-only "living chamber" around each stage (D21).

	Each builder makes decorative parts under `folder` (never colliding, queried or touched)
	and returns a list of animated items for BackdropController:

		{ kind = "sway",  part, pivot: CFrame, offset: CFrame, angle: number (rad), speed: number (Hz), phase: number, axis: "X"|"Z" }
		{ kind = "flow",  part, from: Vector3, to: Vector3, speed: number (studs/s), offset: number (0..1), rotation: CFrame? }
		{ kind = "drift", part, origin: Vector3, radius: Vector3, speed: number, phase: number, wind: number }
		{ kind = "blink", part, open: CFrame, closed: CFrame, period: number, offset: number }  -- eyelids
		{ kind = "pulse", part, size: Vector3, heart: number, breath: number, axes: Vector3? }  -- axes: which size axes scale (rods: 0,1,1)

	"sway" rotates `offset` (the part relative to its pivot) about the pivot; cilia use a phase
	that runs along the row so they beat in a travelling (metachronal) wave like real cilia.
	"pulse" scales with the host heartbeat and breathing (AmbienceController).

	Coordinates match the stage modules (src/server/Maps/*): +Z is the attackers' side.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshLibrary = require(ReplicatedStorage.Shared.World.MeshLibrary)

local Backdrops = {}

export type Item = { [string]: any }

local function part(folder: Instance, props: { [string]: any }): BasePart
	-- An imported mesh template (MeshConfig.Swaps, by Name) replaces the primitive when present.
	local p = MeshLibrary.make(props.Name, props.ClassName or "Part")
	local isMesh = p:IsA("MeshPart")
	local ownLook = isMesh and MeshLibrary.hasLook(p)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		if key == "ClassName" or (isMesh and key == "Shape") then
			continue
		end
		if ownLook and (key == "Color" or key == "Material") then
			continue
		end
		(p :: any)[key] = value
	end
	p.Parent = folder
	return p
end

local function ball(
	folder: Instance,
	position: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): BasePart
	return part(folder, {
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * diameter,
		CFrame = CFrame.new(position),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Transparency = transparency or 0,
	})
end

-- Cylinder from a to b (axis = part X).
local function rod(
	folder: Instance,
	a: Vector3,
	b: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?
): BasePart
	local axis = (b - a).Unit
	local helper = if math.abs(axis.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local side = axis:Cross(helper).Unit
	local up = side:Cross(axis).Unit
	return part(folder, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new((b - a).Magnitude, diameter, diameter),
		CFrame = CFrame.fromMatrix((a + b) / 2, axis, up),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- A vertical stalk (cilium / hair) whose base is the pivot: returns the sway item.
local function stalk(
	folder: Instance,
	root: Vector3,
	length: number,
	width: number,
	lean: Vector3,
	color: Color3,
	material: Enum.Material?,
	angle: number,
	speed: number,
	phase: number,
	axis: string
): Item
	local dir = (Vector3.yAxis + lean).Unit
	local p = rod(folder, root, root + dir * length, width, color, material)
	local pivot = CFrame.new(root)
	return {
		kind = "sway",
		part = p,
		pivot = pivot,
		offset = pivot:ToObjectSpace(p.CFrame),
		angle = angle,
		speed = speed,
		phase = phase,
		axis = axis,
	}
end

-- ── Stage 1: outside, on the face ───────────────────────────────────────────
-- Ground rises 0 → 40 from the lip (+Z) to the nose; the nose mountain is centred at
-- (0, 300, −650). Everything here is far beyond the play space and hazed by the atmosphere.
function Backdrops.NoseStage(folder: Instance, rng: Random): { Item }
	local items: { any } = {}
	local SKIN = Color3.fromRGB(226, 166, 146)
	local SKIN_DARK = Color3.fromRGB(190, 124, 108)
	local HAIR = Color3.fromRGB(52, 36, 28)

	-- Cheeks rising either side, forehead and brow far up behind the nose.
	for _, side in { -1, 1 } do
		ball(folder, Vector3.new(side * 1250, 150, -350), 1700, SKIN, Enum.Material.Sand)
		ball(folder, Vector3.new(side * 900, 700, -1250), 900, SKIN_DARK, Enum.Material.Sand)
	end
	ball(folder, Vector3.new(0, 1900, -2300), 2600, SKIN, Enum.Material.Sand)

	-- The eyes: sclera, iris and pupil looking down at the battlefield; eyelids blink.
	for _, side in { -1, 1 } do
		local centre = Vector3.new(side * 760, 1050, -1500)
		local look = (Vector3.new(0, 0, 300) - centre).Unit
		ball(folder, centre, 520, Color3.fromRGB(246, 240, 236), Enum.Material.SmoothPlastic)
		ball(folder, centre + look * 200, 230, Color3.fromRGB(70, 110, 150), Enum.Material.Glass)
		ball(folder, centre + look * 250, 110, Color3.fromRGB(10, 8, 10), Enum.Material.SmoothPlastic)
		-- Upper lid: a skin dome that drops over the eye for a quick blink.
		local lidOpen = CFrame.new(centre + Vector3.new(0, 300, 80))
		local lidClosed = CFrame.new(centre + Vector3.new(0, 60, 120))
		local lid = ball(folder, lidOpen.Position, 600, SKIN_DARK, Enum.Material.Sand)
		table.insert(items, {
			kind = "blink",
			part = lid,
			open = lidOpen,
			closed = lidClosed,
			period = 7,
			offset = if side < 0 then 0 else 0.02,
		})
		-- Lashes and brow hairs.
		for i = -6, 6 do
			local root = centre + Vector3.new(i * 32, 250, 230)
			table.insert(
				items,
				stalk(
					folder,
					root,
					140,
					7,
					Vector3.new(0, 0.2, 0.9),
					HAIR,
					Enum.Material.Wood,
					math.rad(3),
					0.12,
					i * 0.3,
					"X"
				)
			)
			local brow = centre + Vector3.new(i * 40 + side * 20, 470 - math.abs(i) * 6, 160)
			table.insert(
				items,
				stalk(
					folder,
					brow,
					120,
					10,
					Vector3.new(side * 0.8, 0.3, 0.2),
					HAIR,
					Enum.Material.Wood,
					math.rad(2),
					0.08,
					i * 0.4,
					"Z"
				)
			)
		end
	end

	-- Behind the attackers: the lower lip and the dark gap of the mouth.
	rod(
		folder,
		Vector3.new(-900, -260, 1150),
		Vector3.new(900, -260, 1150),
		420,
		Color3.fromRGB(170, 60, 66),
		Enum.Material.Sand
	)
	rod(
		folder,
		Vector3.new(-800, -120, 900),
		Vector3.new(800, -120, 900),
		140,
		Color3.fromRGB(24, 8, 12),
		Enum.Material.SmoothPlastic
	)

	-- Drifting skin flakes and dust over the battlefield, carried by the breath.
	for _ = 1, 22 do
		local flake = part(folder, {
			Size = Vector3.new(rng:NextNumber(4, 9), 0.4, rng:NextNumber(4, 9)),
			Color = Color3.fromRGB(246, 226, 212),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.15,
		})
		table.insert(items, {
			kind = "drift",
			part = flake,
			origin = Vector3.new(rng:NextNumber(-200, 200), rng:NextNumber(60, 190), rng:NextNumber(-300, 420)),
			radius = Vector3.new(rng:NextNumber(15, 40), rng:NextNumber(8, 20), rng:NextNumber(15, 40)),
			speed = rng:NextNumber(0.04, 0.09),
			phase = rng:NextNumber(0, 6.28),
			wind = rng:NextNumber(30, 70),
		})
	end
	return items
end

-- ── Stage 2: inside the nasal cavity ───────────────────────────────────────
-- Terrain tube: floor rises 0 → 40 from +Z to −Z; open at z ≈ 560 (nostril, daylight) and
-- z ≈ −680 (throat). Roof ≈ floor + 260.
function Backdrops.NostrilStage(folder: Instance, rng: Random): { Item }
	local items: { any } = {}
	local TISSUE = Color3.fromRGB(150, 44, 58)
	local DEEP = Color3.fromRGB(92, 20, 34)
	local MEMBRANE = Color3.fromRGB(232, 140, 150)
	local BLOOD = Color3.fromRGB(196, 20, 40)
	local HAIR = Color3.fromRGB(40, 28, 24)

	-- 1. Out through the nostril (+Z): the outside world. The curve of the giant upper lip,
	--    the far cheek, and facial hairs the size of towers swaying against the daylight.
	ball(folder, Vector3.new(0, -2300, 2900), 4400, Color3.fromRGB(226, 160, 140), Enum.Material.Sand)
	ball(folder, Vector3.new(-2600, -400, 3600), 3600, Color3.fromRGB(214, 148, 128), Enum.Material.Sand)
	ball(folder, Vector3.new(2600, -500, 3400), 3400, Color3.fromRGB(220, 154, 134), Enum.Material.Sand)
	for i = 1, 9 do
		local x = -900 + (i - 1) * 225 + rng:NextNumber(-80, 80)
		local z = rng:NextNumber(1100, 1700)
		local root = Vector3.new(x, -60 - z * 0.15, z)
		local lean = Vector3.new(rng:NextNumber(-0.3, 0.3), 0, rng:NextNumber(-0.5, -0.15))
		table.insert(
			items,
			stalk(
				folder,
				root,
				rng:NextNumber(700, 1100),
				rng:NextNumber(22, 34),
				lean,
				HAIR,
				Enum.Material.Wood,
				math.rad(rng:NextNumber(1.5, 3)),
				rng:NextNumber(0.05, 0.09),
				rng:NextNumber(0, 6.28),
				"X"
			)
		)
	end

	-- 2. Overhead: hanging mucosa lobes under the roof that swell with each breath and throb
	--    with the heartbeat, and blood vessels with red cells streaming along them.
	for i = 1, 16 do
		local z = -420 + (i - 1) * 56 + rng:NextNumber(-20, 20)
		local floor = if z > 150 then 3 elseif z > -60 then 9 else 30
		local x = rng:NextNumber(-110, 110)
		local d = rng:NextNumber(40, 90)
		local lobe = ball(
			folder,
			Vector3.new(x, floor + rng:NextNumber(185, 215), z),
			d,
			MEMBRANE:Lerp(TISSUE, rng:NextNumber(0, 0.6)),
			Enum.Material.Glass,
			0.15
		)
		table.insert(items, { kind = "pulse", part = lobe, size = lobe.Size, heart = 0.025, breath = 0.07 })
		-- A drip of mucus hanging from some lobes.
		if i % 3 == 0 then
			local drip = rod(
				folder,
				lobe.Position - Vector3.new(0, d * 0.45, 0),
				lobe.Position - Vector3.new(0, d * 0.45 + 50, 0),
				3,
				Color3.fromRGB(206, 232, 110),
				Enum.Material.Glass
			)
			drip.Transparency = 0.35
			table.insert(items, {
				kind = "pulse",
				part = drip,
				size = drip.Size,
				heart = 0,
				breath = 0.12,
				axes = Vector3.new(1, 0.3, 0.3),
			})
		end
	end
	for v = 1, 4 do
		local x = -90 + (v - 1) * 60
		local a = Vector3.new(x + rng:NextNumber(-20, 20), 225, 560)
		local b = Vector3.new(x + rng:NextNumber(-40, 40), 250, -680)
		local vessel = rod(folder, a, b, 7, BLOOD, Enum.Material.Neon)
		vessel.Transparency = 0.55
		table.insert(
			items,
			{ kind = "pulse", part = vessel, size = vessel.Size, heart = 0.18, breath = 0, axes = Vector3.new(0, 1, 1) }
		)
		for c = 1, 14 do
			local cell = part(folder, {
				Name = "RedBloodCell",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.6, 6, 6),
				Color = Color3.fromRGB(220, 30, 40),
				Material = Enum.Material.SmoothPlastic,
			})
			table.insert(items, {
				kind = "flow",
				part = cell,
				from = a,
				to = b,
				speed = rng:NextNumber(55, 80),
				offset = (c - 1) / 14 + rng:NextNumber(0, 0.03),
				rotation = CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), 0),
			})
		end
	end

	-- 3. Down the throat (−Z): a vast dark chamber. Rows of giant cilia beating in a
	--    travelling wave, swollen tissue walls throbbing with the heartbeat, a faint glow deep in.
	for row = 0, 4 do
		for i = 0, 9 do
			local x = -360 + i * 80 + rng:NextNumber(-20, 20)
			local z = -820 - row * 130
			local root = Vector3.new(x, -40 - row * 20, z)
			-- Phase advances along the row and down the chamber: a metachronal wave.
			table.insert(
				items,
				stalk(
					folder,
					root,
					rng:NextNumber(260, 340),
					10,
					Vector3.new(0, 0, 0.05),
					Color3.fromRGB(240, 170, 180),
					Enum.Material.SmoothPlastic,
					math.rad(14),
					0.32,
					i * 0.55 + row * 0.9,
					"X"
				)
			)
		end
	end
	for i = 1, 10 do
		local side = if i % 2 == 0 then -1 else 1
		local wall = ball(
			folder,
			Vector3.new(side * rng:NextNumber(380, 620), rng:NextNumber(-100, 400), -700 - i * 110),
			rng:NextNumber(420, 700),
			DEEP:Lerp(TISSUE, rng:NextNumber(0, 0.5)),
			Enum.Material.Sand
		)
		table.insert(items, { kind = "pulse", part = wall, size = wall.Size, heart = 0.012, breath = 0.03 })
	end
	ball(folder, Vector3.new(0, 150, -2100), 1600, DEEP, Enum.Material.Sand)
	local glow = ball(folder, Vector3.new(0, 120, -1450), 160, Color3.fromRGB(255, 90, 90), Enum.Material.Neon, 0.4)
	table.insert(items, { kind = "pulse", part = glow, size = glow.Size, heart = 0.2, breath = 0.05 })

	-- 4. Big airborne particles drifting on the breath through the cavity above the fight.
	for _ = 1, 26 do
		local p = ball(
			folder,
			Vector3.zero,
			rng:NextNumber(2.5, 7),
			Color3.fromRGB(236, 220, 170):Lerp(MEMBRANE, rng:NextNumber()),
			Enum.Material.SmoothPlastic,
			0.1
		)
		table.insert(items, {
			kind = "drift",
			part = p,
			origin = Vector3.new(rng:NextNumber(-120, 120), rng:NextNumber(70, 170), rng:NextNumber(-400, 420)),
			radius = Vector3.new(rng:NextNumber(10, 30), rng:NextNumber(6, 18), rng:NextNumber(10, 30)),
			speed = rng:NextNumber(0.05, 0.12),
			phase = rng:NextNumber(0, 6.28),
			wind = rng:NextNumber(30, 70), -- studs travelled toward −Z at full inhale
		})
	end
	return items
end

-- ── Stage 3: the lungs ──────────────────────────────────────────────────────
-- Matches src/server/Maps/LungStage.luau: trachea along +Z (centre y≈51, radius 56) from the
-- mouth at z≈680 down to the junction at z≈175, two bronchi, and the alveolar chamber, an
-- ellipsoid centred (0, 70, −330) with radii (300, 150, 230). Everything here sits on the
-- airway roofs, well above head height, so it never blocks a firing line.
function Backdrops.LungStage(folder: Instance, rng: Random): { Item }
	local items: { any } = {}
	local ALVEOLUS = Color3.fromRGB(246, 178, 186)
	local MEMBRANE = Color3.fromRGB(255, 214, 220)
	local CAPILLARY = Color3.fromRGB(200, 48, 70)
	local CELL = Color3.fromRGB(214, 40, 52)
	local OXYGEN = Color3.fromRGB(170, 220, 255)
	local CENTRE = Vector3.new(0, 70, -330)
	local RADII = Vector3.new(300, 150, 230)

	-- Height of the chamber roof above (x, z), or nil outside its footprint.
	local function roofY(x: number, z: number): number?
		local u = 1 - (x / RADII.X) ^ 2 - ((z - CENTRE.Z) / RADII.Z) ^ 2
		if u <= 0 then
			return nil
		end
		return CENTRE.Y + RADII.Y * math.sqrt(u)
	end

	-- 1. Trachea: cilia lining the upper wall, beating toward the mouth in a travelling wave.
	local TRACHEA_Y, TRACHEA_R = 51, 52
	for ring = 0, 15 do
		local z = 640 - ring * 28
		for k = 0, 6 do
			local angle = math.rad(35 + k * 18.3) -- upper arc only
			local dir = Vector3.new(math.cos(angle), math.sin(angle), 0)
			local root = Vector3.new(dir.X * TRACHEA_R, TRACHEA_Y + dir.Y * TRACHEA_R, z + rng:NextNumber(-6, 6))
			table.insert(
				items,
				stalk(
					folder,
					root,
					rng:NextNumber(6, 10),
					0.7,
					-dir - Vector3.yAxis, -- pointing in from the wall
					MEMBRANE:Lerp(ALVEOLUS, rng:NextNumber()),
					Enum.Material.SmoothPlastic,
					math.rad(22),
					1.4,
					ring * 0.6 + k * 0.15,
					"X"
				)
			)
		end
	end

	-- 2. Alveolar chamber roof: clusters of air sacs that swell on every inhale, laced with
	--    capillaries that carry a steady stream of red blood cells.
	local sacs: { Vector3 } = {}
	for _ = 1, 34 do
		local x = rng:NextNumber(-0.75, 0.75) * RADII.X
		local z = CENTRE.Z + rng:NextNumber(-0.75, 0.75) * RADII.Z
		local top = roofY(x, z)
		if top and top > 150 then
			for _ = 1, rng:NextInteger(2, 4) do
				local position = Vector3.new(x, top - rng:NextNumber(8, 18), z)
					+ Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(-4, 4), rng:NextNumber(-14, 14))
				local sac = ball(
					folder,
					position,
					rng:NextNumber(14, 30),
					ALVEOLUS:Lerp(MEMBRANE, rng:NextNumber()),
					Enum.Material.Glass,
					0.35
				)
				table.insert(items, { kind = "pulse", part = sac, size = sac.Size, heart = 0.01, breath = 0.12 })
				table.insert(sacs, position)
			end
		end
	end
	local links = 0
	for i = 1, #sacs - 1, 2 do
		local a, b = sacs[i], sacs[i + 1]
		if (a - b).Magnitude > 12 and (a - b).Magnitude < 140 and links < 18 then
			links += 1
			local vessel = rod(folder, a, b, 2.4, CAPILLARY, Enum.Material.Glass)
			vessel.Transparency = 0.3
			table.insert(items, {
				kind = "pulse",
				part = vessel,
				size = vessel.Size,
				heart = 0.15,
				breath = 0,
				axes = Vector3.new(0, 1, 1),
			})
			for c = 1, 4 do
				local cell = part(folder, {
					Name = "RedBloodCell",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.7, 1.9, 1.9),
					Color = CELL,
					Material = Enum.Material.SmoothPlastic,
				})
				table.insert(items, {
					kind = "flow",
					part = cell,
					from = a,
					to = b,
					speed = rng:NextNumber(8, 14),
					offset = (c - 1) / 4 + rng:NextNumber(0, 0.05),
					rotation = CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), 0),
				})
			end
		end
	end

	-- 3. Oxygen motes drifting through the chamber and bronchi, pulled deeper on each breath.
	for _ = 1, 40 do
		local p = ball(folder, Vector3.zero, rng:NextNumber(0.8, 2.2), OXYGEN, Enum.Material.Neon, 0.25)
		table.insert(items, {
			kind = "drift",
			part = p,
			origin = Vector3.new(rng:NextNumber(-220, 220), rng:NextNumber(40, 150), rng:NextNumber(-480, 120)),
			radius = Vector3.new(rng:NextNumber(6, 20), rng:NextNumber(4, 12), rng:NextNumber(6, 20)),
			speed = rng:NextNumber(0.05, 0.12),
			phase = rng:NextNumber(0, 6.28),
			wind = rng:NextNumber(15, 40),
		})
	end

	-- 4. Beyond the trachea mouth (+Z): the larynx. Two vocal folds and a dim pulsing throat.
	for side = -1, 1, 2 do
		local fold =
			ball(folder, Vector3.new(side * 95, 60, 860), 150, Color3.fromRGB(236, 196, 196), Enum.Material.Sand)
		table.insert(items, { kind = "pulse", part = fold, size = fold.Size, heart = 0.01, breath = 0.04 })
	end
	ball(folder, Vector3.new(0, 80, 1250), 900, Color3.fromRGB(120, 40, 52), Enum.Material.Sand)
	local glow = ball(folder, Vector3.new(0, 70, 1000), 120, Color3.fromRGB(255, 120, 110), Enum.Material.Neon, 0.5)
	table.insert(items, { kind = "pulse", part = glow, size = glow.Size, heart = 0.18, breath = 0.06 })
	return items
end

return Backdrops
