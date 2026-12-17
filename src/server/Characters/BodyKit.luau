--!strict
--[[
	BodyKit (ModuleScript, ServerScriptService.Server.Characters.BodyKit)
	Helper for the faction body builders (ImmuneBodies / PathogenBodies). Not auto-loaded.

	Every part made here is visual only: CanCollide/CanQuery/CanTouch false, Massless,
	CastShadow off for small bits. Weapon raycasts only ever hit the real R15 parts.

	Body space: CFrames are relative to the UpperTorso; -Z is the character's forward.

	API:
		BodyKit.new(model, torso, center) -> Kit
		kit:ball(name, diameter, offset, color, material?, transparency?) -> Part
		kit:box(name, size, offset, color, material?, transparency?) -> Part
		kit:cyl(name, length, diameter, offset, color, material?, transparency?) -> Part   -- along offset's X
		kit:rod(name, from, to, diameter, color, material?) -> Part                      -- cylinder between two points
		kit:wedge(name, size, offset, color, material?) -> WedgePart
		kit:wiggleChain(name, offset, segments, length, diameter, color, opts) -> { Part }
			Visual segments joined by Motor6Ds tagged "CW_Wiggle"; BodyMotionController
			(client) animates their Transform. opts: amp (rad), freq (Hz), material, taper, tipColor.
		BodyKit.sphere(count) -> { Vector3 }    -- evenly spread unit vectors
]]

local CollectionService = game:GetService("CollectionService")

local BodyKit = {}
BodyKit.__index = BodyKit

export type Kit = typeof(setmetatable({} :: { model: Model, torso: BasePart, center: CFrame, count: number }, BodyKit))

function BodyKit.new(model: Model, torso: BasePart, center: CFrame): Kit
	return setmetatable({ model = model, torso = torso, center = center, count = 0 }, BodyKit)
end

local function prep(part: BasePart, color: Color3, material: Enum.Material?, transparency: number?)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	if part.Size.Magnitude < 1.2 then
		part.CastShadow = false
	end
end

function BodyKit.place(self: Kit, part: BasePart, offset: CFrame)
	self.count += 1
	part.CFrame = self.torso.CFrame * self.center * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = self.torso
	weld.Part1 = part
	weld.Parent = part
	part.Parent = self.model
end

function BodyKit.ball(
	self: Kit,
	name: string,
	diameter: number,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * diameter
	prep(p, color, material, transparency)
	self:place(p, offset)
	return p
end

function BodyKit.box(
	self: Kit,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	prep(p, color, material, transparency)
	self:place(p, offset)
	return p
end

function BodyKit.cyl(
	self: Kit,
	name: string,
	length: number,
	diameter: number,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(length, diameter, diameter)
	prep(p, color, material, transparency)
	self:place(p, offset)
	return p
end

-- Cylinder spanning two body-space points.
function BodyKit.rod(
	self: Kit,
	name: string,
	from: Vector3,
	to: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?
): Part
	local length = (to - from).Magnitude
	local cf = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0)
	return self:cyl(name, math.max(length, 0.05), diameter, cf, color, material)
end

function BodyKit.wedge(
	self: Kit,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Size = size
	prep(p, color, material, nil)
	self:place(p, offset)
	return p
end

export type WiggleOpts = {
	amp: number?, -- radians per joint
	freq: number?, -- Hz
	material: Enum.Material?,
	taper: number?, -- diameter multiplier at the tip (default 0.5)
	tipColor: Color3?,
	axis: string?, -- "Y" (side to side, default) or "X" (up and down)
}

-- A chain of segments hanging off `offset` (body space), extending along the offset's +Z.
function BodyKit.wiggleChain(
	self: Kit,
	name: string,
	offset: CFrame,
	segments: number,
	length: number,
	diameter: number,
	color: Color3,
	opts: WiggleOpts?
): { Part }
	local o: WiggleOpts = opts or {}
	local segLen = length / segments
	local parts = {}
	local prev: BasePart = self.torso
	local prevC0 = self.center * offset
	for i = 1, segments do
		local t = (i - 1) / math.max(segments - 1, 1)
		local d = diameter * (1 + ((o.taper or 0.5) - 1) * t)
		local seg = Instance.new("Part")
		seg.Name = `{name}{i}`
		seg.Size = Vector3.new(d, d, segLen)
		prep(seg, if i == segments and o.tipColor then o.tipColor else color, o.material, nil)
		seg.CastShadow = false
		seg.CFrame = prev.CFrame * prevC0 * CFrame.new(0, 0, segLen / 2)
		local motor = Instance.new("Motor6D")
		motor.Name = `CW_Wiggle_{name}{i}`
		motor.Part0 = prev
		motor.Part1 = seg
		motor.C0 = prevC0
		motor.C1 = CFrame.new(0, 0, -segLen / 2)
		motor:SetAttribute("Amp", o.amp or 0.35)
		motor:SetAttribute("Freq", o.freq or 3)
		motor:SetAttribute("Phase", i * 0.9)
		motor:SetAttribute("Axis", o.axis or "Y")
		motor.Parent = seg
		seg.Parent = self.model
		CollectionService:AddTag(motor, "CW_Wiggle")
		self.count += 1
		table.insert(parts, seg)
		prev = seg
		prevC0 = CFrame.new(0, 0, segLen / 2)
	end
	return parts
end

-- Evenly spread `count` unit vectors on a sphere (Fibonacci lattice).
function BodyKit.sphere(count: number): { Vector3 }
	local points = {}
	local golden = math.pi * (3 - math.sqrt(5))
	for i = 0, count - 1 do
		local y = 1 - (i / math.max(count - 1, 1)) * 2
		local radius = math.sqrt(math.max(0, 1 - y * y))
		local theta = golden * i
		table.insert(points, Vector3.new(math.cos(theta) * radius, y, math.sin(theta) * radius))
	end
	return points
end

-- CFrame at the origin looking along `dir` (safe for straight up/down).
function BodyKit.facing(dir: Vector3): CFrame
	local up = if math.abs(dir.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	return CFrame.lookAt(Vector3.zero, dir, up)
end

return BodyKit
