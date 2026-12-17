--!strict
--[[
	ModelBuilder (ModuleScript, ReplicatedStorage.Shared.Weapons.ModelBuilder)

	Builds placeholder weapon models from Parts (no asset IDs), one archetype per
	visual style, tinted by the weapon's visual palette and flavoured by faction:
	immune weapons are clean white medical hardware with blue light strips;
	pathogen weapons are organic, lumpy and spiked with glowing veins.

	Returned Model layout (both first-person viewmodel and third-person world model):
		Model
		  Handle (PrimaryPart, at the grip; barrel points toward -Z)
		    Attachment "Muzzle"    barrel tip (tracers / muzzle flash / projectile spawn)
		    Attachment "Aim"       sight line point (ADS aligns this to the camera)
		    Attachment "LeftGrip"  where the off-hand holds the weapon
		  ...detail parts, welded to Handle with WeldConstraints

	To swap in real art later: replace build(def) with a clone of a model from
	ReplicatedStorage.Assets.Weapons[def.id] that has the same Handle + attachments.
	Nothing else in the weapon system needs to change.
]]

local WeaponTypes = require(script.Parent.WeaponTypes)
local WeaponSkins = require(script.Parent.WeaponSkins)

type WeaponDef = WeaponTypes.WeaponDef

local ModelBuilder = {}

type Builder = {
	model: Model,
	handle: BasePart,
	def: WeaponDef,
	visual: any, -- def.visual with the equipped skin applied (WeaponSkins.visual)
	pathogen: boolean,
}

local function newPart(shape: Enum.PartType?, className: string?): BasePart
	local p: BasePart
	if className == "WedgePart" then
		p = Instance.new("WedgePart")
	else
		local part = Instance.new("Part")
		part.Shape = shape or Enum.PartType.Block
		p = part
	end
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- Adds a part positioned in Handle-local space.
local function add(
	b: Builder,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): BasePart
	local p = newPart(shape)
	p.Name = name
	p.Size = size
	p.CFrame = b.handle.CFrame * cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if b.visual.bodyMaterial and color == b.visual.body then
		p.Material = b.visual.bodyMaterial
	end
	p.Transparency = transparency or 0
	p.Parent = b.model
	return p
end

-- Cylinder along Z (Roblox cylinders run along X, so rotate 90° about Y).
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0)
-- Cylinder along Y
local ALONG_Y = CFrame.Angles(0, 0, math.rad(90))

local function cylZ(
	b: Builder,
	name: string,
	length: number,
	diameter: number,
	z: number,
	y: number,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	x: number?
): BasePart
	return add(
		b,
		name,
		Enum.PartType.Cylinder,
		Vector3.new(length, diameter, diameter),
		CFrame.new(x or 0, y, z) * ALONG_Z,
		color,
		material,
		transparency
	)
end

local function ball(
	b: Builder,
	name: string,
	diameter: number,
	pos: Vector3,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): BasePart
	return add(b, name, Enum.PartType.Ball, Vector3.one * diameter, CFrame.new(pos), color, material, transparency)
end

local function box(
	b: Builder,
	name: string,
	size: Vector3,
	pos: Vector3,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	rot: CFrame?
): BasePart
	return add(
		b,
		name,
		Enum.PartType.Block,
		size,
		CFrame.new(pos) * (rot or CFrame.identity),
		color,
		material,
		transparency
	)
end

local function attach(b: Builder, name: string, pos: Vector3)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = pos
	a.Parent = b.handle
end

-- Faction flavour applied to every archetype.
local function flavour(b: Builder, length: number, height: number)
	local v = b.visual
	if b.pathogen then
		-- organic lumps and spikes along the body
		local rng = Random.new(#b.def.id * 7919)
		for i = 1, 5 do
			local z = -length * (0.1 + 0.15 * i)
			local x = (rng:NextNumber() - 0.5) * 0.25
			ball(
				b,
				"Lump",
				0.18 + rng:NextNumber() * 0.12,
				Vector3.new(x, height * 0.55, z),
				v.body:Lerp(Color3.new(0, 0, 0), 0.2),
				Enum.Material.SmoothPlastic
			)
		end
		for i = 1, 4 do
			local angle = (i / 4) * math.pi * 2
			local spike = add(
				b,
				"Spike",
				Enum.PartType.Cylinder,
				Vector3.new(0.28, 0.05, 0.05),
				CFrame.new(math.cos(angle) * 0.14, height * 0.3 + math.sin(angle) * 0.14, -length * 0.45)
					* CFrame.Angles(0, 0, angle),
				v.accent
			)
			spike.Material = Enum.Material.SmoothPlastic
		end
		-- glowing vein
		box(
			b,
			"Vein",
			Vector3.new(0.04, 0.04, length * 0.6),
			Vector3.new(0.13, height * 0.4, -length * 0.35),
			v.glow,
			Enum.Material.Neon
		)
	else
		-- clean light strips on both sides
		box(
			b,
			"StripL",
			Vector3.new(0.02, 0.04, length * 0.4),
			Vector3.new(-0.13, height * 0.35, -length * 0.3),
			v.glow,
			Enum.Material.Neon
		)
		box(
			b,
			"StripR",
			Vector3.new(0.02, 0.04, length * 0.4),
			Vector3.new(0.13, height * 0.35, -length * 0.3),
			v.glow,
			Enum.Material.Neon
		)
	end
end

local Archetypes: { [string]: (Builder) -> () } = {}

Archetypes.Syringe = function(b)
	local v = b.visual
	box(b, "Receiver", Vector3.new(0.24, 0.32, 1.1), Vector3.new(0, 0.12, -0.45), v.body)
	cylZ(b, "Reservoir", 0.9, 0.26, -0.55, 0.42, v.accent, Enum.Material.Glass, 0.45)
	cylZ(b, "Serum", 0.84, 0.18, -0.55, 0.42, v.glow, Enum.Material.Neon, 0.15)
	cylZ(b, "Barrel", 0.9, 0.09, -1.4, 0.16, v.body:Lerp(Color3.new(0.6, 0.6, 0.65), 0.6), Enum.Material.Metal)
	cylZ(b, "Needle", 0.35, 0.04, -2.0, 0.16, Color3.fromRGB(200, 205, 215), Enum.Material.Metal)
	cylZ(b, "Plunger", 0.5, 0.16, 0.25, 0.2, v.body)
	box(b, "Stock", Vector3.new(0.18, 0.34, 0.12), Vector3.new(0, 0.12, 0.52), v.accent)
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.18, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	box(
		b,
		"Mag",
		Vector3.new(0.14, 0.45, 0.22),
		Vector3.new(0, -0.22, -0.5),
		v.accent,
		nil,
		nil,
		CFrame.Angles(math.rad(10), 0, 0)
	)
	attach(b, "Muzzle", Vector3.new(0, 0.16, -2.2))
	attach(b, "Aim", Vector3.new(0, 0.62, -0.3))
	attach(b, "LeftGrip", Vector3.new(0, 0.0, -1.0))
	flavour(b, 1.8, 0.4)
end

Archetypes.Organic = function(b)
	local v = b.visual
	ball(b, "Core", 0.55, Vector3.new(0, 0.16, -0.35), v.body)
	cylZ(b, "Body", 1.2, 0.32, -0.7, 0.16, v.body)
	ball(b, "Gland", 0.32, Vector3.new(0, 0.42, -0.55), v.glow, Enum.Material.Neon, 0.2)
	cylZ(b, "Barrel", 1.0, 0.14, -1.6, 0.18, v.accent)
	ball(b, "Tip", 0.2, Vector3.new(0, 0.18, -2.1), v.glow, Enum.Material.Neon)
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.18, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.35),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	ball(b, "Sac", 0.38, Vector3.new(0, -0.25, -0.6), v.accent)
	cylZ(b, "Stock", 0.6, 0.22, 0.35, 0.12, v.body:Lerp(Color3.new(0, 0, 0), 0.2))
	attach(b, "Muzzle", Vector3.new(0, 0.18, -2.25))
	attach(b, "Aim", Vector3.new(0, 0.62, -0.3))
	attach(b, "LeftGrip", Vector3.new(0, 0.0, -1.1))
	flavour(b, 1.9, 0.4)
end

Archetypes.Shotgun = function(b)
	local v = b.visual
	box(b, "Receiver", Vector3.new(0.28, 0.34, 0.9), Vector3.new(0, 0.12, -0.35), v.body)
	cylZ(b, "BarrelTop", 1.3, 0.16, -1.3, 0.22, v.body:Lerp(Color3.new(0.5, 0.5, 0.55), 0.5), Enum.Material.Metal)
	cylZ(b, "Tube", 1.1, 0.14, -1.2, 0.04, v.body)
	box(b, "Pump", Vector3.new(0.26, 0.2, 0.5), Vector3.new(0, 0.04, -1.0), v.accent)
	-- antibody "Y" emblem
	box(b, "Y1", Vector3.new(0.03, 0.18, 0.04), Vector3.new(0.15, 0.2, -0.3), v.glow, Enum.Material.Neon)
	box(
		b,
		"Y2",
		Vector3.new(0.03, 0.12, 0.04),
		Vector3.new(0.15, 0.32, -0.25),
		v.glow,
		Enum.Material.Neon,
		nil,
		CFrame.Angles(math.rad(35), 0, 0)
	)
	box(
		b,
		"Y3",
		Vector3.new(0.03, 0.12, 0.04),
		Vector3.new(0.15, 0.32, -0.35),
		v.glow,
		Enum.Material.Neon,
		nil,
		CFrame.Angles(math.rad(-35), 0, 0)
	)
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.18, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	box(b, "Stock", Vector3.new(0.2, 0.3, 0.6), Vector3.new(0, 0.05, 0.4), v.accent)
	attach(b, "Muzzle", Vector3.new(0, 0.22, -1.95))
	attach(b, "Aim", Vector3.new(0, 0.5, -0.3))
	attach(b, "LeftGrip", Vector3.new(0, -0.05, -1.0))
	flavour(b, 1.6, 0.4)
end

Archetypes.Drum = function(b)
	local v = b.visual
	ball(b, "Body", 0.6, Vector3.new(0, 0.12, -0.35), v.body)
	cylZ(b, "Barrel", 1.2, 0.2, -1.2, 0.18, v.body:Lerp(Color3.new(0, 0, 0), 0.2))
	-- drum full of rod-shaped bacteria
	add(
		b,
		"Drum",
		Enum.PartType.Cylinder,
		Vector3.new(0.3, 0.7, 0.7),
		CFrame.new(0, -0.18, -0.65) * ALONG_Y,
		v.accent,
		Enum.Material.Glass,
		0.35
	)
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		cylZ(b, "Rod", 0.18, 0.08, -0.65 + math.sin(a) * 0.2, -0.18, v.glow, Enum.Material.Neon, nil, math.cos(a) * 0.2)
	end
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.18, 0.1),
		v.body:Lerp(Color3.new(0, 0, 0), 0.35),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	attach(b, "Muzzle", Vector3.new(0, 0.18, -1.85))
	attach(b, "Aim", Vector3.new(0, 0.55, -0.3))
	attach(b, "LeftGrip", Vector3.new(0, 0.0, -1.1))
	flavour(b, 1.6, 0.4)
end

Archetypes.Sniper = function(b)
	local v = b.visual
	box(b, "Receiver", Vector3.new(0.22, 0.3, 1.2), Vector3.new(0, 0.12, -0.4), v.body)
	cylZ(b, "Barrel", 2.0, 0.1, -2.0, 0.16, v.body:Lerp(Color3.new(0.5, 0.5, 0.55), 0.5), Enum.Material.Metal)
	cylZ(b, "Suppressor", 0.45, 0.16, -3.1, 0.16, v.accent)
	cylZ(b, "Scope", 0.9, 0.2, -0.45, 0.48, Color3.fromRGB(35, 38, 45), Enum.Material.Metal)
	cylZ(b, "Lens", 0.02, 0.18, -0.92, 0.48, v.glow, Enum.Material.Neon, 0.3)
	box(
		b,
		"Bolt",
		Vector3.new(0.18, 0.05, 0.05),
		Vector3.new(0.18, 0.22, -0.05),
		Color3.fromRGB(180, 185, 195),
		Enum.Material.Metal
	)
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.18, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	box(b, "Stock", Vector3.new(0.18, 0.38, 0.8), Vector3.new(0, 0.05, 0.55), v.accent)
	attach(b, "Muzzle", Vector3.new(0, 0.16, -3.35))
	attach(b, "Aim", Vector3.new(0, 0.48, -0.2))
	attach(b, "LeftGrip", Vector3.new(0, 0.0, -1.1))
	flavour(b, 2.2, 0.4)
end

Archetypes.LMG = function(b)
	local v = b.visual
	box(b, "Receiver", Vector3.new(0.34, 0.42, 1.3), Vector3.new(0, 0.12, -0.5), v.body)
	cylZ(b, "Barrel", 1.4, 0.16, -1.8, 0.18, v.body:Lerp(Color3.new(0.4, 0.4, 0.45), 0.6), Enum.Material.Metal)
	for i = 1, 4 do
		cylZ(b, "CoolRing", 0.06, 0.24, -1.3 - i * 0.22, 0.18, v.accent)
	end
	add(
		b,
		"Drum",
		Enum.PartType.Cylinder,
		Vector3.new(0.25, 0.75, 0.75),
		CFrame.new(-0.28, -0.1, -0.6),
		v.accent,
		Enum.Material.Glass,
		0.3
	)
	add(
		b,
		"DrumCore",
		Enum.PartType.Cylinder,
		Vector3.new(0.2, 0.55, 0.55),
		CFrame.new(-0.28, -0.1, -0.6),
		v.glow,
		Enum.Material.Neon,
		0.25
	)
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.2, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	box(b, "Stock", Vector3.new(0.22, 0.36, 0.6), Vector3.new(0, 0.08, 0.45), v.accent)
	box(b, "Handle2", Vector3.new(0.08, 0.08, 0.4), Vector3.new(0, 0.42, -0.5), Color3.fromRGB(50, 52, 60))
	attach(b, "Muzzle", Vector3.new(0, 0.18, -2.55))
	attach(b, "Aim", Vector3.new(0, 0.58, -0.3))
	attach(b, "LeftGrip", Vector3.new(0, -0.05, -1.25))
	flavour(b, 2.0, 0.5)
end

Archetypes.Launcher = function(b)
	local v = b.visual
	cylZ(b, "Tube", 1.9, 0.42, -0.8, 0.22, v.body)
	cylZ(b, "TubeMouth", 0.12, 0.5, -1.75, 0.22, v.accent)
	cylZ(b, "Capsule", 0.5, 0.3, -1.5, 0.22, v.glow, Enum.Material.Neon, 0.2)
	box(b, "Sight", Vector3.new(0.06, 0.2, 0.06), Vector3.new(0, 0.5, -0.9), v.accent)
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.18, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	box(
		b,
		"ForeGrip",
		Vector3.new(0.14, 0.35, 0.16),
		Vector3.new(0, -0.15, -1.0),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3)
	)
	attach(b, "Muzzle", Vector3.new(0, 0.22, -1.85))
	attach(b, "Aim", Vector3.new(0, 0.62, -0.3))
	attach(b, "LeftGrip", Vector3.new(0, -0.15, -1.0))
	flavour(b, 1.8, 0.5)
end

Archetypes.Cannon = function(b)
	local v = b.visual
	box(b, "Housing", Vector3.new(0.5, 0.5, 1.4), Vector3.new(0, 0.18, -0.6), v.body)
	ball(b, "Orb", 0.42, Vector3.new(0, 0.18, -0.65), v.glow, Enum.Material.Neon, 0.1)
	for i = 1, 3 do
		cylZ(b, "Ring", 0.08, 0.62, -0.2 - i * 0.3, 0.18, v.accent)
	end
	cylZ(b, "Emitter", 0.8, 0.3, -1.6, 0.18, v.accent)
	cylZ(b, "EmitterGlow", 0.05, 0.24, -2.02, 0.18, v.glow, Enum.Material.Neon)
	box(
		b,
		"Grip",
		Vector3.new(0.16, 0.42, 0.18),
		Vector3.new(0, -0.2, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	box(
		b,
		"ForeGrip",
		Vector3.new(0.14, 0.35, 0.16),
		Vector3.new(0, -0.18, -1.1),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3)
	)
	attach(b, "Muzzle", Vector3.new(0, 0.18, -2.1))
	attach(b, "Aim", Vector3.new(0, 0.7, -0.3))
	attach(b, "LeftGrip", Vector3.new(0, -0.18, -1.1))
	flavour(b, 1.8, 0.6)
end

Archetypes.SMG = function(b)
	local v = b.visual
	box(b, "Receiver", Vector3.new(0.22, 0.3, 0.8), Vector3.new(0, 0.12, -0.3), v.body)
	cylZ(b, "Barrel", 0.5, 0.1, -0.95, 0.14, v.body:Lerp(Color3.new(0.5, 0.5, 0.55), 0.5), Enum.Material.Metal)
	add(
		b,
		"Coil",
		Enum.PartType.Cylinder,
		Vector3.new(0.4, 0.2, 0.2),
		CFrame.new(0, 0.34, -0.4) * ALONG_Z,
		v.glow,
		Enum.Material.Neon,
		0.2
	)
	box(
		b,
		"Grip",
		Vector3.new(0.14, 0.4, 0.16),
		Vector3.new(0, -0.18, 0.02),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-15), 0, 0)
	)
	box(b, "Mag", Vector3.new(0.12, 0.55, 0.16), Vector3.new(0, -0.3, -0.4), v.accent)
	box(b, "Stock", Vector3.new(0.06, 0.2, 0.45), Vector3.new(0, 0.1, 0.3), v.accent)
	attach(b, "Muzzle", Vector3.new(0, 0.14, -1.22))
	attach(b, "Aim", Vector3.new(0, 0.5, -0.2))
	attach(b, "LeftGrip", Vector3.new(0, -0.3, -0.4))
	flavour(b, 1.1, 0.35)
end

Archetypes.Pistol = function(b)
	local v = b.visual
	box(b, "Slide", Vector3.new(0.16, 0.18, 0.7), Vector3.new(0, 0.12, -0.25), v.body)
	box(b, "Frame", Vector3.new(0.14, 0.1, 0.55), Vector3.new(0, 0.0, -0.2), v.accent)
	box(
		b,
		"Grip",
		Vector3.new(0.14, 0.4, 0.18),
		Vector3.new(0, -0.16, 0.0),
		v.body:Lerp(Color3.new(0, 0, 0), 0.3),
		nil,
		nil,
		CFrame.Angles(math.rad(-12), 0, 0)
	)
	box(b, "Glow", Vector3.new(0.02, 0.04, 0.4), Vector3.new(0.085, 0.14, -0.25), v.glow, Enum.Material.Neon)
	attach(b, "Muzzle", Vector3.new(0, 0.12, -0.62))
	attach(b, "Aim", Vector3.new(0, 0.3, -0.1))
	attach(b, "LeftGrip", Vector3.new(-0.05, -0.15, 0.02))
end

Archetypes.Grenade = function(b)
	local v = b.visual
	ball(
		b,
		"Shell",
		0.5,
		Vector3.new(0, 0, -0.1),
		v.body,
		b.pathogen and Enum.Material.SmoothPlastic or Enum.Material.Glass,
		b.pathogen and 0 or 0.2
	)
	ball(b, "Core", 0.34, Vector3.new(0, 0, -0.1), v.glow, Enum.Material.Neon, 0.1)
	cylZ(b, "Band", 0.1, 0.52, -0.1, 0, v.accent)
	box(
		b,
		"Pin",
		Vector3.new(0.06, 0.14, 0.06),
		Vector3.new(0, 0.28, -0.1),
		Color3.fromRGB(200, 200, 210),
		Enum.Material.Metal
	)
	attach(b, "Muzzle", Vector3.new(0, 0, -0.1))
	attach(b, "Aim", Vector3.new(0, 0.4, 0))
	attach(b, "LeftGrip", Vector3.new(0, 0, 0))
end

local CATEGORY_DEFAULT: { [string]: string } = {
	AR = "Syringe",
	SMG = "SMG",
	Shotgun = "Shotgun",
	Sniper = "Sniper",
	LMG = "LMG",
	Pistol = "Pistol",
	Launcher = "Launcher",
	Cannon = "Cannon",
	Grenade = "Grenade",
}

local function weldAll(model: Model, handle: BasePart)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= handle then
			local w = Instance.new("WeldConstraint")
			w.Part0 = handle
			w.Part1 = d
			w.Parent = d
		end
	end
end

--[[
	build(def, scale?, skinId?) -> Model
	skinId: a WeaponSkins id; recolours the model (cosmetic only).
	scale 1 = viewmodel size. World models attached to characters use ~0.8-1.
	All parts are non-colliding, non-queryable and massless.
]]
function ModelBuilder.build(def: WeaponDef, scale: number?, skinId: string?): Model
	local model = Instance.new("Model")
	model.Name = def.id
	local handle = newPart(Enum.PartType.Block)
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.1, 0.1, 0.1)
	handle.Transparency = 1
	handle.CFrame = CFrame.identity
	handle.Parent = model
	model.PrimaryPart = handle

	local b: Builder = {
		model = model,
		handle = handle,
		def = def,
		visual = WeaponSkins.visual(def, skinId),
		pathogen = def.faction == "Pathogen",
	}
	local style = def.visual.style or CATEGORY_DEFAULT[def.category] or "Syringe"
	local archetype = Archetypes[style] or Archetypes.Syringe
	archetype(b)

	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	weldAll(model, handle)
	model:SetAttribute("WeaponId", def.id)
	model:SetAttribute("SkinId", b.visual.skinId)
	return model
end

--[[
	buildArms(faction) -> Model with "LeftArm" and "RightArm" parts for the first-person view.
	The weapon controller positions each arm between an off-screen shoulder and the grip.
]]
function ModelBuilder.buildArms(faction: string): Model
	local arms = Instance.new("Model")
	arms.Name = "Arms"
	local pathogen = faction == "Pathogen"
	local skin = pathogen and Color3.fromRGB(95, 160, 70) or Color3.fromRGB(235, 238, 245)
	local cuff = pathogen and Color3.fromRGB(150, 60, 170) or Color3.fromRGB(40, 140, 255)
	for _, side in { "Left", "Right" } do
		local arm = newPart(Enum.PartType.Block)
		arm.Name = side .. "Arm"
		arm.Size = Vector3.new(0.28, 0.28, 2.2)
		arm.Color = skin
		arm.Material = pathogen and Enum.Material.SmoothPlastic or Enum.Material.SmoothPlastic
		arm.Anchored = true
		arm.Parent = arms
		local band = newPart(Enum.PartType.Block)
		band.Name = side .. "Cuff"
		band.Size = Vector3.new(0.3, 0.3, 0.25)
		band.Color = cuff
		band.Material = Enum.Material.Neon
		band.Anchored = true
		band.Parent = arms
	end
	return arms
end

return ModelBuilder
