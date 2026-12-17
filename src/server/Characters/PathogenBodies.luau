--!strict
--[[
	PathogenBodies (ModuleScript, ServerScriptService.Server.Characters.PathogenBodies)
	Not auto-loaded. Per-class Pathogen bodies built from parts (BodyKit).

	Shared read: dark capsid or cell wall in the faction colour, neon detail tips
	(strain colour), a slit visor facing forward. Silhouettes per class:

		Influenza   capsid sphere covered in spike proteins (two spike kinds: HA bulbs, NA flat tips)
		Corona      fewer, larger club-shaped spikes forming a crown ring
		Bacterium   upright rod (bacillus) with pili hairs and a long animated flagellum
		Toxic       grape cluster of cocci (staph) dripping glowing toxin
		Swarm       chain of small cocci with several animated flagella
		Spreader    bacteriophage: geometric head on a tail sheath with spider legs
		Armored     spore: thick layered coat plates and a hardened shell ridge
		Mutant      lopsided lumpy mass, random spikes and glowing cracks
]]

local BodyKit = require(script.Parent.BodyKit)

type Kit = BodyKit.Kit

export type Palette = { Primary: Color3, Secondary: Color3, Accent: Color3 }

local PathogenBodies = {}

local function dark(c: Color3, t: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), t)
end

local function slitVisor(kit: Kit, p: Palette, forwardZ: number, width: number, y: number?)
	kit:box("Visor", Vector3.new(width, 0.3, 0.35), CFrame.new(0, y or 0.45, forwardZ), p.Accent, Enum.Material.Neon)
	kit:box(
		"VisorBrow",
		Vector3.new(width + 0.3, 0.22, 0.4),
		CFrame.new(0, (y or 0.45) + 0.3, forwardZ + 0.05) * CFrame.Angles(math.rad(-12), 0, 0),
		dark(p.Primary, 0.55)
	)
end

local function spikes(
	kit: Kit,
	p: Palette,
	radius: number,
	count: number,
	stalk: number,
	bulb: number,
	skipForward: number
)
	for i, dir in BodyKit.sphere(count) do
		if dir.Z > -skipForward then
			local look = BodyKit.facing(dir)
			kit:box(
				`Spike{i}`,
				Vector3.new(0.22, 0.22, stalk),
				look * CFrame.new(0, 0, -(radius + stalk / 2 - 0.1)),
				dark(p.Primary, 0.3)
			)
			if i % 2 == 0 then
				kit:ball(
					`SpikeTip{i}`,
					bulb,
					look * CFrame.new(0, 0, -(radius + stalk)),
					p.Secondary,
					Enum.Material.Neon
				)
			else
				-- neuraminidase-style flat mushroom tip
				kit:cyl(
					`SpikeCap{i}`,
					0.18,
					bulb * 1.1,
					look * CFrame.new(0, 0, -(radius + stalk)) * CFrame.Angles(0, math.rad(90), 0),
					p.Secondary:Lerp(p.Accent, 0.4),
					Enum.Material.Neon
				)
			end
		end
	end
end

local function pili(kit: Kit, p: Palette, axisHalf: number, radius: number, count: number)
	for i = 1, count do
		local a = i * 2.39996
		local y = ((i / count) * 2 - 1) * axisHalf
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = Vector3.new(0, y, 0) + dir * (radius - 0.05)
		kit:rod(
			`Pilus{i}`,
			from,
			from + dir * 0.7 + Vector3.new(0, 0.15, 0),
			0.07,
			p.Secondary:Lerp(Color3.new(1, 1, 1), 0.3)
		)
	end
end

local BUILDERS: { [string]: (Kit, Palette) -> () } = {}

BUILDERS.Influenza = function(kit, p)
	local r = 1.95
	kit:ball("Capsid", r * 2, CFrame.identity, p.Primary, Enum.Material.Slate)
	kit:ball("Envelope", r * 2.08, CFrame.identity, p.Primary:Lerp(p.Secondary, 0.15), Enum.Material.Glass, 0.6)
	spikes(kit, p, r, 22, 1.0, 0.55, 0.75)
	slitVisor(kit, p, -r + 0.1, 1.8)
end

BUILDERS.Corona = function(kit, p)
	local r = 2.0
	kit:ball("Capsid", r * 2, CFrame.identity, p.Primary, Enum.Material.Slate)
	-- crown: a ring of big club spikes around the equator, plus a few on top
	for i = 1, 12 do
		local a = (i / 12) * math.pi * 2
		local dir = Vector3.new(math.cos(a), math.sin(i * 1.7) * 0.25, math.sin(a)).Unit
		if dir.Z > -0.8 then
			local look = BodyKit.facing(dir)
			kit:box(`Club{i}`, Vector3.new(0.3, 0.3, 1.2), look * CFrame.new(0, 0, -(r + 0.5)), dark(p.Primary, 0.25))
			kit:ball(`ClubHead{i}`, 0.85, look * CFrame.new(0, 0, -(r + 1.2)), p.Secondary, Enum.Material.Neon)
		end
	end
	for i, dir in BodyKit.sphere(8) do
		if dir.Y > 0.5 then
			local look = BodyKit.facing(dir)
			kit:box(
				`TopClub{i}`,
				Vector3.new(0.25, 0.25, 0.9),
				look * CFrame.new(0, 0, -(r + 0.35)),
				dark(p.Primary, 0.25)
			)
			kit:ball(`TopClubHead{i}`, 0.65, look * CFrame.new(0, 0, -(r + 0.9)), p.Secondary, Enum.Material.Neon)
		end
	end
	slitVisor(kit, p, -r + 0.1, 1.7)
end

BUILDERS.Bacterium = function(kit, p)
	-- upright rod: cylinder + two hemispheres
	local radius, half = 1.55, 1.3
	kit:cyl("Rod", half * 2, radius * 2, CFrame.Angles(0, 0, math.pi / 2), p.Primary, Enum.Material.SmoothPlastic)
	kit:ball("RodTop", radius * 2, CFrame.new(0, half, 0), p.Primary)
	kit:ball("RodBottom", radius * 2, CFrame.new(0, -half, 0), p.Primary)
	kit:cyl(
		"CellWall",
		half * 2 + 0.2,
		radius * 2.12,
		CFrame.Angles(0, 0, math.pi / 2),
		dark(p.Primary, 0.2),
		Enum.Material.Glass,
		0.55
	)
	-- nucleoid squiggle visible through the wall
	for i = 1, 4 do
		kit:ball(
			`Nucleoid{i}`,
			0.6,
			CFrame.new(math.sin(i) * 0.5, -1 + i * 0.5, radius - 0.7),
			p.Secondary,
			Enum.Material.Neon,
			0.3
		)
	end
	pili(kit, p, half + 0.4, radius, 18)
	kit:wiggleChain(
		"Flagellum",
		CFrame.new(0, -half - 0.6, radius * 0.4) * CFrame.Angles(math.rad(-25), 0, 0),
		6,
		4.2,
		0.28,
		dark(p.Primary, 0.35),
		{
			amp = 0.45,
			freq = 4,
			taper = 0.4,
			tipColor = p.Secondary,
		}
	)
	slitVisor(kit, p, -radius + 0.08, 1.5, 1.0)
end

BUILDERS.Toxic = function(kit, p)
	-- staph grape cluster
	local cocci = {
		Vector3.new(0, 0.6, 0),
		Vector3.new(-1.1, 0.1, 0.2),
		Vector3.new(1.1, 0.2, 0.1),
		Vector3.new(-0.5, -0.9, 0.3),
		Vector3.new(0.6, -0.9, 0.2),
		Vector3.new(0, 1.6, 0.4),
		Vector3.new(-0.7, 1.2, 0.8),
		Vector3.new(0.8, 1.1, 0.7),
		Vector3.new(0, -0.2, 0.9),
	}
	for i, pos in cocci do
		kit:ball(
			`Coccus{i}`,
			1.6 + (i % 3) * 0.2,
			CFrame.new(pos),
			if i % 2 == 0 then p.Primary else dark(p.Primary, 0.15),
			Enum.Material.SmoothPlastic
		)
	end
	-- toxin drips + glowing vents
	for i = 1, 5 do
		local a = i * 1.3
		local base = Vector3.new(math.cos(a) * 1.1, -1.4, math.sin(a) * 0.9)
		kit:ball(`ToxinDrop{i}`, 0.35, CFrame.new(base), p.Secondary, Enum.Material.Neon, 0.1)
		kit:rod(`ToxinString{i}`, base + Vector3.new(0, 0.5, 0), base, 0.12, p.Secondary)
	end
	for i, pos in { Vector3.new(-1.1, 0.4, -0.6), Vector3.new(1.1, 0.5, -0.6), Vector3.new(0, 1.9, 0) } do
		kit:ball(`Vent{i}`, 0.5, CFrame.new(pos), p.Accent, Enum.Material.Neon)
	end
	slitVisor(kit, p, -0.75, 1.4, 0.7)
end

BUILDERS.Swarm = function(kit, p)
	-- strep chain curling around the body
	for i = 0, 6 do
		local a = i * 0.75
		local pos = Vector3.new(math.sin(a) * 1.2, 1.6 - i * 0.5, math.cos(a) * 0.6)
		kit:ball(
			`Chain{i + 1}`,
			1.25 - i * 0.05,
			CFrame.new(pos),
			if i % 2 == 0 then p.Primary else dark(p.Primary, 0.2)
		)
	end
	for i = 1, 3 do
		kit:wiggleChain(
			`Flagellum{i}`,
			CFrame.new((i - 2) * 0.8, -1.4, 0.6) * CFrame.Angles(math.rad(-40), math.rad((i - 2) * 20), 0),
			5,
			3.2,
			0.18,
			dark(p.Primary, 0.4),
			{ amp = 0.55, freq = 5 + i * 0.6, taper = 0.4, tipColor = p.Secondary }
		)
	end
	slitVisor(kit, p, -1.1, 1.3, 1.0)
end

BUILDERS.Spreader = function(kit, p)
	-- bacteriophage: faceted head (two offset cubes), collar, tail sheath, legs
	local head = CFrame.new(0, 1.3, 0)
	kit:box("HeadA", Vector3.one * 2.0, head, p.Primary, Enum.Material.Metal)
	kit:box(
		"HeadB",
		Vector3.one * 2.0,
		head * CFrame.Angles(math.rad(45), math.rad(45), 0),
		dark(p.Primary, 0.15),
		Enum.Material.Metal
	)
	kit:ball("Genome", 1.6, head, p.Secondary, Enum.Material.Neon, 0.35)
	kit:cyl(
		"Collar",
		0.3,
		1.4,
		CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.pi / 2),
		dark(p.Primary, 0.4),
		Enum.Material.Metal
	)
	kit:cyl(
		"Sheath",
		1.6,
		0.8,
		CFrame.new(0, -0.95, 0) * CFrame.Angles(0, 0, math.pi / 2),
		dark(p.Primary, 0.25),
		Enum.Material.DiamondPlate
	)
	kit:cyl(
		"Baseplate",
		0.25,
		1.6,
		CFrame.new(0, -1.8, 0) * CFrame.Angles(0, 0, math.pi / 2),
		dark(p.Primary, 0.45),
		Enum.Material.Metal
	)
	for i = 1, 6 do
		local a = (i / 6) * math.pi * 2
		local knee = Vector3.new(math.cos(a) * 1.5, -1.2, math.sin(a) * 1.5)
		local foot = Vector3.new(math.cos(a) * 2.0, -2.6, math.sin(a) * 2.0)
		kit:rod(`LegUpper{i}`, Vector3.new(math.cos(a) * 0.6, -1.8, math.sin(a) * 0.6), knee, 0.14, p.Secondary)
		kit:rod(`LegLower{i}`, knee, foot, 0.12, p.Secondary)
	end
	slitVisor(kit, p, -1.45, 1.3, 1.35)
end

BUILDERS.Armored = function(kit, p)
	local r = 2.1
	kit:ball("Core", r * 2, CFrame.identity, dark(p.Primary, 0.1), Enum.Material.Slate)
	-- layered spore coat: overlapping plates in three bands
	for band = -1, 1 do
		local y = band * 0.95
		local ring = math.sqrt(math.max(0.2, 1 - (y / (r + 0.2)) ^ 2)) * (r + 0.15)
		for i = 1, 8 do
			local a = (i / 8) * math.pi * 2 + band * 0.3
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			if dir.Z > -0.85 or band ~= 0 then
				kit:box(
					`CoatPlate{band + 2}_{i}`,
					Vector3.new(1.5, 1.0, 0.3),
					CFrame.new(dir * ring + Vector3.new(0, y, 0))
						* BodyKit.facing(dir)
						* CFrame.Angles(math.rad(-12 * band), 0, 0),
					dark(p.Primary, 0.35 - band * 0.05),
					Enum.Material.Slate
				)
			end
		end
	end
	kit:box("ShellRidge", Vector3.new(0.5, 0.6, r * 2.2), CFrame.new(0, r + 0.05, 0), p.Secondary, Enum.Material.Neon)
	slitVisor(kit, p, -r - 0.15, 1.6)
end

BUILDERS.Mutant = function(kit, p)
	local r = 2.15
	kit:ball("Mass", r * 2, CFrame.identity, p.Primary, Enum.Material.Slate)
	local lumps: { { any } } = {
		{ Vector3.new(1.4, 0.8, 0.3), 1.9 },
		{ Vector3.new(-1.2, -0.6, 0.6), 1.6 },
		{ Vector3.new(0.3, 1.6, 0.7), 1.4 },
		{ Vector3.new(-0.8, 1.0, -0.4), 1.1 },
		{ Vector3.new(0.9, -1.4, 0.1), 1.3 },
	}
	for i, lump in lumps do
		kit:ball(
			`Lump{i}`,
			lump[2],
			CFrame.new(lump[1]),
			if i % 2 == 0 then dark(p.Primary, 0.2) else p.Primary,
			Enum.Material.Slate
		)
	end
	-- glowing cracks
	for i = 1, 7 do
		local a = i * 0.9
		local dir = Vector3.new(math.cos(a), math.sin(i * 1.3) * 0.6, math.sin(a)).Unit
		if dir.Z > -0.6 then
			kit:box(
				`Crack{i}`,
				Vector3.new(0.12, 1.1, 0.1),
				BodyKit.facing(dir) * CFrame.new(0, 0, -r + 0.02) * CFrame.Angles(0, 0, i),
				p.Accent,
				Enum.Material.Neon
			)
		end
	end
	-- asymmetric spikes of random length
	for i, dir in BodyKit.sphere(11) do
		if dir.Z > -0.6 and i % 2 == 1 then
			local len = 0.6 + (i % 4) * 0.45
			kit:wedge(
				`MutSpike{i}`,
				Vector3.new(0.35, 0.35, len),
				BodyKit.facing(dir) * CFrame.new(0, 0, -(r + len / 2 - 0.15)),
				p.Secondary
			)
		end
	end
	slitVisor(kit, p, -r + 0.1, 1.5, 0.3)
end

function PathogenBodies.build(kit: Kit, palette: Palette, className: string?)
	local builder = BUILDERS[className or "Influenza"] or BUILDERS.Influenza
	builder(kit, palette)
end

PathogenBodies.Classes = BUILDERS

return PathogenBodies
