--!strict
--[[
	ImmuneBodies (ModuleScript, ServerScriptService.Server.Characters.ImmuneBodies)
	Not auto-loaded. Per-class Immune System bodies built from parts (BodyKit).

	Shared read: translucent glass membrane, a visible nucleus inside, a glowing tactical
	visor facing forward and dark military gear. Each class changes the silhouette so it
	reads from across a map:

		Rifleman    round cell, harness + chest rig (baseline)
		Neutrophil  small sleek cell, 4-lobed nucleus, light vest, swept-back fins (fast)
		Macrophage  huge lumpy cell, pseudopod arms reaching forward, engulfed debris inside
		Lymphocyte  dense cell, one giant nucleus, ammo backpack + shoulder plates (gunner)
		TCell       round cell with T-cell receptor antennae on top, sniper hood flaps
		BCell       Y-shaped antibodies all over, antibody canister backpack
		Heavy       armoured shell plates, big helmet visor, twin power cells
		Dendritic   star cell with long branched dendrites radiating outward
]]

local BodyKit = require(script.Parent.BodyKit)

type Kit = BodyKit.Kit

local GEAR = Color3.fromRGB(46, 56, 72)
local GEAR_DARK = Color3.fromRGB(30, 36, 46)
local STRAP = Color3.fromRGB(58, 70, 88)

export type Palette = { Primary: Color3, Secondary: Color3, Accent: Color3 }

local ImmuneBodies = {}

local function membrane(kit: Kit, p: Palette, radius: number, squash: Vector3?)
	local m = kit:ball("Membrane", radius * 2, CFrame.identity, p.Primary, Enum.Material.Glass, 0.38)
	if squash then
		m.Size = Vector3.new(radius * 2 * squash.X, radius * 2 * squash.Y, radius * 2 * squash.Z)
	end
	-- inner cytoplasm glow so the cell reads as alive even in dark maps
	kit:ball("Cytoplasm", radius * 1.6, CFrame.identity, p.Primary:Lerp(p.Accent, 0.15), Enum.Material.Neon, 0.85)
end

local function visor(kit: Kit, p: Palette, radius: number, width: number?, y: number?)
	local w = width or radius * 0.95
	kit:box("VisorFrame", Vector3.new(w + 0.25, 0.75, 0.35), CFrame.new(0, y or 0.5, -radius + 0.12), GEAR_DARK)
	kit:box(
		"Visor",
		Vector3.new(w, 0.5, 0.3),
		CFrame.new(0, y or 0.5, -radius + 0.02),
		p.Accent,
		Enum.Material.Neon,
		0.05
	)
end

local function harness(kit: Kit, radius: number)
	for i, angle in { -0.55, 0.55 } do
		kit:cyl(
			`Strap{i}`,
			0.3,
			radius * 2.03,
			CFrame.Angles(0, 0, math.pi / 2) * CFrame.Angles(angle, 0, 0),
			STRAP,
			Enum.Material.Fabric
		)
	end
	kit:cyl(
		"Belt",
		0.35,
		radius * 2.04,
		CFrame.new(0, -radius * 0.45, 0) * CFrame.Angles(0, 0, math.pi / 2),
		STRAP,
		Enum.Material.Fabric
	)
end

local function chestRig(kit: Kit, radius: number)
	for i = -1, 1 do
		kit:box(
			`Pouch{i + 2}`,
			Vector3.new(0.5, 0.65, 0.35),
			CFrame.new(i * 0.6, -0.35, -radius + 0.05),
			GEAR,
			Enum.Material.Fabric
		)
	end
end

local function lobedNucleus(kit: Kit, p: Palette, scale: number, lobes: number)
	local spots = {
		Vector3.new(-0.7, 0.3, 0.2),
		Vector3.new(0.1, 0.65, 0.35),
		Vector3.new(0.75, 0.1, 0.1),
		Vector3.new(0, -0.45, 0.4),
		Vector3.new(-0.3, -0.2, -0.3),
	}
	for i = 1, lobes do
		local s = spots[i]
		kit:ball(`NucleusLobe{i}`, (0.95 + (i % 2) * 0.2) * scale, CFrame.new(s * scale), p.Secondary)
		if i > 1 then
			kit:rod(`NucleusBridge{i}`, spots[i - 1] * scale, s * scale, 0.28 * scale, p.Secondary)
		end
	end
end

local function pseudopods(kit: Kit, p: Palette, radius: number, count: number, size: number)
	for i, dir in BodyKit.sphere(count) do
		if dir.Z < 0.45 then
			kit:ball(
				`Pseudopod{i}`,
				size + (i % 3) * 0.2,
				CFrame.new(dir * (radius - 0.1)),
				p.Primary,
				Enum.Material.Glass,
				0.25
			)
		end
	end
end

local function antibody(kit: Kit, name: string, base: CFrame, color: Color3, size: number)
	-- Y shape: stem + two arms, tips glow
	kit:cyl(
		name .. "Stem",
		0.7 * size,
		0.16 * size,
		base * CFrame.new(0, 0, -0.35 * size) * CFrame.Angles(0, math.rad(90), 0),
		color
	)
	for side = -1, 1, 2 do
		local arm = base * CFrame.new(0, 0, -0.7 * size) * CFrame.Angles(0, math.rad(28 * side), 0)
		kit:cyl(
			name .. "Arm" .. side,
			0.55 * size,
			0.14 * size,
			arm * CFrame.new(0, 0, -0.27 * size) * CFrame.Angles(0, math.rad(90), 0),
			color
		)
		kit:ball(name .. "Tip" .. side, 0.22 * size, arm * CFrame.new(0, 0, -0.56 * size), color, Enum.Material.Neon)
	end
end

local BUILDERS: { [string]: (Kit, Palette) -> () } = {}

BUILDERS.Rifleman = function(kit, p)
	local r = 2.3
	membrane(kit, p, r)
	lobedNucleus(kit, p, 1, 3)
	pseudopods(kit, p, r, 9, 0.85)
	visor(kit, p, r)
	harness(kit, r)
	chestRig(kit, r)
	kit:box("Backpack", Vector3.new(1.4, 1.5, 0.7), CFrame.new(0, 0.1, r - 0.05), GEAR, Enum.Material.Fabric)
end

BUILDERS.Neutrophil = function(kit, p)
	local r = 1.95
	membrane(kit, p, r, Vector3.new(0.95, 1, 1.12))
	lobedNucleus(kit, p, 0.8, 4)
	visor(kit, p, r, 1.7, 0.45)
	-- light vest + swept-back fins (speed read)
	kit:cyl(
		"Vest",
		1.1,
		r * 2.02,
		CFrame.new(0, -0.1, 0) * CFrame.Angles(0, 0, math.pi / 2),
		GEAR,
		Enum.Material.Fabric,
		0
	)
	for side = -1, 1, 2 do
		kit:wedge(
			`Fin{side}`,
			Vector3.new(0.15, 0.7, 1.6),
			CFrame.new(side * (r - 0.1), 0.35, r * 0.55) * CFrame.Angles(math.rad(-15), 0, 0),
			p.Accent:Lerp(Color3.new(1, 1, 1), 0.4),
			Enum.Material.SmoothPlastic
		)
	end
	kit:box("HipPouch", Vector3.new(0.6, 0.5, 0.45), CFrame.new(r * 0.7, -1.2, 0), GEAR, Enum.Material.Fabric)
end

BUILDERS.Macrophage = function(kit, p)
	local r = 2.75
	membrane(kit, p, r, Vector3.new(1.1, 0.95, 1))
	kit:ball("Nucleus", 1.5, CFrame.new(0.3, 0.2, 0.5), p.Secondary)
	-- engulfed debris (phagosomes) floating inside
	for i, pos in { Vector3.new(-0.9, -0.5, 0.1), Vector3.new(0.6, -0.9, -0.4), Vector3.new(-0.4, 0.8, -0.6) } do
		kit:ball(`Phagosome{i}`, 0.75, CFrame.new(pos), Color3.fromRGB(150, 210, 90), Enum.Material.Neon, 0.35)
	end
	pseudopods(kit, p, r, 14, 1.1)
	-- reaching pseudopod arms (wiggle slowly)
	for side = -1, 1, 2 do
		kit:wiggleChain(
			`Reach{side}`,
			CFrame.new(side * (r - 0.4), -0.3, -r * 0.6) * CFrame.Angles(math.rad(10), math.rad(160 + side * 25), 0),
			3,
			2.4,
			0.9,
			p.Primary,
			{ amp = 0.18, freq = 0.8, material = Enum.Material.Glass, taper = 0.6 }
		)
	end
	visor(kit, p, r, 2.2, 0.6)
	for side = -1, 1, 2 do
		kit:box(
			`ShoulderPad{side}`,
			Vector3.new(1.3, 0.45, 1.6),
			CFrame.new(side * (r - 0.3), 1.2, 0) * CFrame.Angles(0, 0, side * 0.5),
			GEAR
		)
	end
	harness(kit, r)
end

BUILDERS.Lymphocyte = function(kit, p)
	local r = 2.2
	membrane(kit, p, r)
	kit:ball("Nucleus", r * 1.55, CFrame.new(0, 0, 0.1), p.Secondary, Enum.Material.SmoothPlastic, 0.05)
	visor(kit, p, r, 1.9, 0.55)
	harness(kit, r)
	-- ammo backpack for the MG + belt feeding over the shoulder
	kit:box("AmmoPack", Vector3.new(1.8, 1.7, 1.1), CFrame.new(0, -0.1, r + 0.2), GEAR)
	kit:box("AmmoPackLid", Vector3.new(1.85, 0.25, 1.15), CFrame.new(0, 0.85, r + 0.2), GEAR_DARK)
	kit:rod(
		"AmmoBelt",
		Vector3.new(0.6, 0.7, r + 0.2),
		Vector3.new(0.9, 0.9, -r + 0.3),
		0.22,
		Color3.fromRGB(200, 170, 60),
		Enum.Material.Metal
	)
	for side = -1, 1, 2 do
		kit:box(
			`Plate{side}`,
			Vector3.new(1.1, 0.35, 1.4),
			CFrame.new(side * (r - 0.2), 1.05, 0) * CFrame.Angles(0, 0, side * 0.45),
			GEAR
		)
	end
end

BUILDERS.TCell = function(kit, p)
	local r = 2.15
	membrane(kit, p, r)
	kit:ball("Nucleus", r * 1.35, CFrame.new(0, -0.1, 0.15), p.Secondary)
	visor(kit, p, r, 1.4, 0.55)
	-- T-cell receptor antennae: thin stalks with forked tips on the crown
	for i, dir in BodyKit.sphere(10) do
		if dir.Y > 0.15 then
			local base = BodyKit.facing(dir) * CFrame.new(0, 0, -r + 0.1)
			kit:cyl(
				`Receptor{i}`,
				0.9,
				0.12,
				base * CFrame.new(0, 0, -0.45) * CFrame.Angles(0, math.rad(90), 0),
				p.Accent:Lerp(Color3.new(1, 1, 1), 0.5)
			)
			kit:ball(`ReceptorTip{i}`, 0.3, base * CFrame.new(0, 0, -0.95), p.Accent, Enum.Material.Neon)
		end
	end
	-- sniper hood flaps (ghillie read)
	for i = 1, 6 do
		local a = (i / 6) * math.pi * 2
		kit:wedge(
			`HoodFlap{i}`,
			Vector3.new(0.12, 1.1, 0.8),
			CFrame.Angles(0, a, 0) * CFrame.new(0, 0.9, r - 0.15) * CFrame.Angles(math.rad(-35), 0, 0),
			Color3.fromRGB(70, 84, 70),
			Enum.Material.Fabric
		)
	end
	harness(kit, r)
end

BUILDERS.BCell = function(kit, p)
	local r = 2.2
	membrane(kit, p, r)
	kit:ball("Nucleus", r * 1.3, CFrame.new(0, 0, 0.2), p.Secondary)
	visor(kit, p, r, 1.8, 0.5)
	for i, dir in BodyKit.sphere(12) do
		if dir.Z > -0.55 then
			antibody(
				kit,
				`Antibody{i}`,
				BodyKit.facing(dir) * CFrame.new(0, 0, -r + 0.2),
				p.Accent:Lerp(Color3.new(1, 1, 1), 0.3),
				1
			)
		end
	end
	-- antibody canister backpack
	kit:cyl(
		"Canister",
		1.8,
		1.0,
		CFrame.new(0, 0.1, r + 0.35) * CFrame.Angles(0, 0, math.pi / 2),
		p.Accent,
		Enum.Material.Glass,
		0.3
	)
	kit:cyl("CanisterCapTop", 0.2, 1.1, CFrame.new(0, 1.05, r + 0.35) * CFrame.Angles(0, 0, math.pi / 2), GEAR_DARK)
	kit:cyl("CanisterCapBottom", 0.2, 1.1, CFrame.new(0, -0.85, r + 0.35) * CFrame.Angles(0, 0, math.pi / 2), GEAR_DARK)
	harness(kit, r)
end

BUILDERS.Heavy = function(kit, p)
	local r = 2.45
	membrane(kit, p, r)
	lobedNucleus(kit, p, 1.05, 3)
	-- armoured shell plates around the cell
	for i, dir in BodyKit.sphere(14) do
		if dir.Z > -0.6 or math.abs(dir.Y) > 0.5 then
			kit:box(
				`ArmorPlate{i}`,
				Vector3.new(1.25, 1.25, 0.22),
				BodyKit.facing(dir) * CFrame.new(0, 0, -r + 0.02),
				GEAR,
				Enum.Material.DiamondPlate
			)
		end
	end
	-- helmet + big visor
	kit:ball("Helmet", r * 1.25, CFrame.new(0, r * 0.55, 0.1), GEAR_DARK, Enum.Material.Metal)
	visor(kit, p, r, 2.4, 0.75)
	-- twin power cells on the back
	for side = -1, 1, 2 do
		kit:cyl(
			`PowerCell{side}`,
			1.9,
			0.75,
			CFrame.new(side * 0.55, 0, r + 0.3) * CFrame.Angles(0, 0, math.pi / 2),
			p.Accent,
			Enum.Material.Neon,
			0.2
		)
	end
end

BUILDERS.Dendritic = function(kit, p)
	local r = 1.9
	membrane(kit, p, r)
	kit:ball("Nucleus", r * 1.1, CFrame.new(0, 0, 0.2), p.Secondary)
	visor(kit, p, r, 1.5, 0.45)
	-- long branched dendrites radiating out: the star silhouette
	for i, dir in BodyKit.sphere(8) do
		if dir.Z > -0.7 then
			local base = BodyKit.facing(dir)
			local tip = dir * (r + 2.1)
			kit:rod(`Dendrite{i}`, dir * (r - 0.3), tip, 0.32, p.Primary, Enum.Material.Glass)
			for b = -1, 1, 2 do
				local branch = (base * CFrame.Angles(0, math.rad(35 * b), 0)).LookVector
				kit:rod(`Branch{i}_{b}`, tip, tip + branch * 0.9, 0.18, p.Primary, Enum.Material.Glass)
				kit:ball(`BranchTip{i}_{b}`, 0.26, CFrame.new(tip + branch * 0.9), p.Accent, Enum.Material.Neon)
			end
		end
	end
	harness(kit, r)
end

function ImmuneBodies.build(kit: Kit, palette: Palette, className: string?)
	local builder = BUILDERS[className or "Rifleman"] or BUILDERS.Rifleman
	builder(kit, palette)
end

ImmuneBodies.Classes = BUILDERS

return ImmuneBodies
