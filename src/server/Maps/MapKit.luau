--!strict
--[[
	MapKit (ModuleScript, ServerScriptService.Server.Maps.MapKit)
	Not auto-loaded. Small helpers for building maps from code: anchored parts,
	wedges, cylinders, balls, and spawn markers. Every map module uses these so
	collision/material conventions stay consistent.

	Conventions:
	- Everything is Anchored. Decorative parts use CanCollide = false.
	- Cover / walkable parts keep CanCollide = true and CanQuery = true
	  (so bullets hit them).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshLibrary = require(ReplicatedStorage.Shared.World.MeshLibrary)

local MapKit = {}

export type PartProps = { [string]: any }

function MapKit.part(parent: Instance, props: PartProps): BasePart
	local className = props.ClassName or "Part"
	-- An imported mesh template (MeshConfig.Swaps) replaces the primitive when present.
	local part = MeshLibrary.make(props.Name, className)
	local isMesh = part:IsA("MeshPart")
	local ownLook = isMesh and MeshLibrary.hasLook(part)
	part.Anchored = true
	part.CanTouch = false -- nothing in the game uses Touched on map geometry; skips touch broadphase
	if not isMesh then
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
	end
	for key, value in props do
		if key == "ClassName" or (isMesh and key == "Shape") then
			continue
		end
		if ownLook and (key == "Color" or key == "Material") then
			continue
		end
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

function MapKit.block(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	return MapKit.part(parent, {
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

function MapKit.wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	return MapKit.part(parent, {
		ClassName = "WedgePart",
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

function MapKit.ball(
	parent: Instance,
	name: string,
	diameter: number,
	position: Vector3,
	color: Color3,
	material: Enum.Material?
): BasePart
	return MapKit.part(parent, {
		Name = name,
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * diameter,
		CFrame = CFrame.new(position),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- A box with rounded vertical and top edges (radius `radius`, default 1, clamped to the
-- box). Built from up to 15 primitives in a Model named `name`; the bottom stays square
-- (it sits on the ground). `props` are applied to every piece (e.g. Transparency,
-- CanCollide; key "Attributes" = table of attributes). Returns the model and its main
-- piece (full Z depth, so a SurfaceGui on its Front/Back face spans the box).
-- Use it instead of `block` for anything players see up close (Risto: sharp block edges).
function MapKit.rounded(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	radius: number?,
	props: PartProps?
): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = name
	local r = math.max(0, math.min(radius or 1, size.X / 2 - 0.05, size.Z / 2 - 0.05, size.Y / 2))
	local extra = props or {}
	local function piece(shape: Enum.PartType, pieceSize: Vector3, offset: CFrame): BasePart
		local p = MapKit.part(model, {
			Name = name,
			Shape = shape,
			Size = pieceSize,
			CFrame = cframe * offset,
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			-- Edge pieces don't need their own shadow (the body casts it).
			CastShadow = shape == Enum.PartType.Block,
		})
		for key, value in extra do
			if key == "Attributes" then
				for attribute, v in value do
					p:SetAttribute(attribute, v)
				end
			else
				(p :: any)[key] = value
			end
		end
		return p
	end
	local X, Y, Z = size.X, size.Y, size.Z
	if r < 0.15 then
		local only = piece(Enum.PartType.Block, size, CFrame.identity)
		model.Parent = parent
		return model, only
	end
	local B = Enum.PartType.Block
	local C = Enum.PartType.Cylinder
	local bodyH = Y - r
	local bodyY = -r / 2
	local ix, iz = X / 2 - r, Z / 2 - r
	-- Body (below the rounded top band): a cross of two boxes + four vertical edge cylinders.
	local main = piece(B, Vector3.new(X - 2 * r, bodyH, Z), CFrame.new(0, bodyY, 0))
	piece(B, Vector3.new(X, bodyH, Z - 2 * r), CFrame.new(0, bodyY, 0))
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(C, Vector3.new(bodyH, 2 * r, 2 * r), CFrame.new(sx * ix, bodyY, sz * iz) * upright)
		end
	end
	-- Top band: flat inner top, edge cylinders along X and Z, balls on the corners.
	local topY = Y / 2 - r
	piece(B, Vector3.new(X - 2 * r, r, Z - 2 * r), CFrame.new(0, Y / 2 - r / 2, 0))
	for _, sz in { -1, 1 } do
		piece(C, Vector3.new(X - 2 * r, 2 * r, 2 * r), CFrame.new(0, topY, sz * iz))
	end
	local alongZ = CFrame.Angles(0, math.pi / 2, 0)
	for _, sx in { -1, 1 } do
		piece(C, Vector3.new(Z - 2 * r, 2 * r, 2 * r), CFrame.new(sx * ix, topY, 0) * alongZ)
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(Enum.PartType.Ball, Vector3.one * 2 * r, CFrame.new(sx * ix, topY, sz * iz))
		end
	end
	model.Parent = parent
	return model, main
end

-- Cylinder whose axis runs from `a` to `b`.
function MapKit.tube(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material?
): BasePart
	local length = (b - a).Magnitude
	local mid = (a + b) / 2
	-- Cylinder axis is the part's X axis: build the frame with X along a→b directly.
	local axis = (b - a).Unit
	local helper = if math.abs(axis.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local side = axis:Cross(helper).Unit
	local up = side:Cross(axis).Unit
	return MapKit.part(parent, {
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(length, diameter, diameter),
		CFrame = CFrame.fromMatrix(mid, axis, up),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Flat beam (walkway, bridge deck, railing) from `a` to `b`, level across its width.
-- Unlike `ramp`, it may slope along its length and is thin, so it works for bridges.
function MapKit.plank(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?
): BasePart
	local forward = (b - a).Unit
	local helper = if math.abs(forward.Y) > 0.99 then Vector3.zAxis else Vector3.yAxis
	local right = forward:Cross(helper).Unit
	local up = right:Cross(forward).Unit
	return MapKit.part(parent, {
		Name = name,
		Size = Vector3.new(width, thickness, (b - a).Magnitude),
		CFrame = CFrame.fromMatrix((a + b) / 2, right, up, -forward),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Climbable vine/tendril hanging on a wall face. `base` is the bottom centre of the vine on
-- the face, `normal` points out of the wall (horizontal). Tagged "Climbable" for the
-- MovementController's contextual climb; knots are visual only.
function MapKit.climbVine(
	parent: Instance,
	base: Vector3,
	height: number,
	normal: Vector3,
	width: number,
	color: Color3
): BasePart
	local out = Vector3.new(normal.X, 0, normal.Z).Unit
	local right = Vector3.yAxis:Cross(out)
	local vine = MapKit.part(parent, {
		Name = "ClimbVine",
		Size = Vector3.new(width, height, 0.6),
		CFrame = CFrame.fromMatrix(base + Vector3.new(0, height / 2, 0) + out * 0.3, right, Vector3.yAxis, out),
		Color = color,
		Material = Enum.Material.Fabric,
	})
	CollectionService:AddTag(vine, "Climbable")
	for y = 2, height - 1, 3 do
		local knot = MapKit.ball(
			parent,
			"VineKnot",
			width * 0.45,
			base + Vector3.new(0, y, 0) + out * 0.7,
			color:Lerp(Color3.new(0, 0, 0), 0.25),
			Enum.Material.Fabric
		)
		knot.CanCollide = false
		knot.CanQuery = false
		knot.CastShadow = false
	end
	return vine
end

-- Ramp between two points: `low` is the bottom edge center, `high` the top edge center.
-- Uses a WedgePart (its sloped face points toward the part's front, -Z, so the
-- tall side is at the back). If ramps ever appear reversed in Studio, fix it here only.
function MapKit.ramp(
	parent: Instance,
	name: string,
	low: Vector3,
	high: Vector3,
	width: number,
	color: Color3,
	material: Enum.Material?
): BasePart
	local rise = high.Y - low.Y
	local flatLow = Vector3.new(low.X, 0, low.Z)
	local flatHigh = Vector3.new(high.X, 0, high.Z)
	local run = (flatHigh - flatLow).Magnitude
	local downhill = (flatLow - flatHigh).Unit
	local center = Vector3.new((low.X + high.X) / 2, low.Y + rise / 2, (low.Z + high.Z) / 2)
	return MapKit.part(parent, {
		ClassName = "WedgePart",
		Name = name,
		Size = Vector3.new(width, rise, run),
		CFrame = CFrame.lookAt(center, center + downhill),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Invisible marker part for a spawn point. Characters spawn above it, facing its LookVector.
function MapKit.spawn(parent: Instance, team: string, cframe: CFrame): BasePart
	local marker = MapKit.part(parent, {
		Name = `Spawn_{team}`,
		Size = Vector3.new(4, 1, 4),
		CFrame = cframe,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	marker:SetAttribute("SpawnTeam", team)
	return marker
end

-- Ammo resupply station (weapons system's ResupplyService refills ammo near parts
-- tagged "AmmoResupply"; optional Team attribute restricts it to one faction).
function MapKit.resupply(parent: Instance, position: Vector3, team: string?): BasePart
	local color = if team == "Pathogen" then Color3.fromRGB(120, 220, 60) else Color3.fromRGB(70, 180, 255)
	local base = MapKit.part(parent, {
		Name = "ResupplyBase",
		Size = Vector3.new(5, 1, 5),
		CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)),
		Color = Color3.fromRGB(40, 44, 54),
		Material = Enum.Material.Metal,
	})
	local capsule = MapKit.part(parent, {
		Name = "AmmoResupply",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(4, 2.4, 2.4),
		CFrame = CFrame.new(position + Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	if team then
		capsule:SetAttribute("Team", team)
	end
	CollectionService:AddTag(capsule, "AmmoResupply")
	capsule:SetAttribute("PulseScale", 0.08)
	CollectionService:AddTag(capsule, "Pulse")
	MapKit.light(capsule, color, 14, 1.5)
	local _ = base
	return capsule
end

-- Glowing light source helper.
function MapKit.light(part: BasePart, color: Color3, range: number, brightness: number?)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness or 2
	light.Shadows = false
	light.Parent = part
	return light
end

-- Lays `count` glowing vessels across walkable surfaces inside the box
-- (center, half extents) by raycasting down onto the map. Decorative only:
-- no collision, query or touch. Each segment is tagged Pulse with PulseSync so
-- it throbs with the host's heartbeat (client EnvironmentController).
-- `tuning` is AmbienceConfig.Vein. `rayTop` keeps rays under a roof.
function MapKit.surfaceVeins(
	parent: Instance,
	mapRoot: Instance,
	center: Vector3,
	half: Vector3,
	count: number,
	color: Color3,
	tuning: any,
	seed: number,
	rayTop: number?
)
	local CollectionService = game:GetService("CollectionService")
	local rng = Random.new(seed)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { mapRoot }
	local top = rayTop or (center.Y + half.Y + 60)
	local depth = top - (center.Y - half.Y) + 20

	local function probe(x: number, z: number): RaycastResult?
		local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -depth, 0), params)
		if hit and hit.Normal.Y >= tuning.MinNormalY and hit.Instance.CanCollide then
			return hit
		end
		return nil
	end

	local placed = 0
	local attempts = 0
	while placed < count and attempts < count * 6 do
		attempts += 1
		local x = center.X + rng:NextNumber(-half.X, half.X)
		local z = center.Z + rng:NextNumber(-half.Z, half.Z)
		local hit = probe(x, z)
		if hit then
			placed += 1
			local point = hit.Position
			local heading = rng:NextNumber(0, math.pi * 2)
			local width = tuning.Width * rng:NextNumber(0.6, 1.2)
			for _ = 1, tuning.Segments do
				heading += rng:NextNumber(-0.7, 0.7)
				local length = rng:NextNumber(tuning.SegmentLength.Min, tuning.SegmentLength.Max)
				local nx = point.X + math.cos(heading) * length
				local nz = point.Z + math.sin(heading) * length
				local nextHit = probe(nx, nz)
				if not nextHit or math.abs(nextHit.Position.Y - point.Y) > tuning.MaxStep then
					break
				end
				local a = point + Vector3.new(0, tuning.Thickness * 0.3, 0)
				local b = nextHit.Position + Vector3.new(0, tuning.Thickness * 0.3, 0)
				local segment = MapKit.part(parent, {
					Name = "Vein",
					Size = Vector3.new(width, tuning.Thickness, (b - a).Magnitude + width * 0.5),
					CFrame = CFrame.lookAt((a + b) / 2, b),
					Color = color,
					Material = Enum.Material.Neon,
					Transparency = 0.15,
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					CastShadow = false,
				})
				segment:SetAttribute("PulseScale", tuning.PulseScale)
				segment:SetAttribute("PulseSync", true)
				CollectionService:AddTag(segment, "Pulse")
				width *= 0.85
				point = nextHit.Position
			end
		end
	end
	return placed
end

-- Giant decorative scenery in a ring outside the playable area, to sell the
-- scale of the body. No collision, queries, touch or shadows.
-- style "Hairs": towering leaning hair shafts + huge skin mounds.
-- style "Gyri":  enormous folded cortex ridges (horizontal cylinders) + dark sulci.
function MapKit.vista(
	parent: Instance,
	center: Vector3,
	half: Vector3,
	style: string,
	color: Color3,
	accent: Color3,
	tuning: any,
	seed: number
)
	local rng = Random.new(seed)
	local folder = Instance.new("Folder")
	folder.Name = "Vista"
	folder.Parent = parent
	local function decor(part: BasePart)
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
	end
	local ground = center.Y - half.Y
	for i = 1, tuning.Count do
		local angle = (i / tuning.Count) * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		-- Ellipse hugging the map's footprint, pushed out by RingPadding..+RingSpread.
		local pad = tuning.RingPadding + rng:NextNumber(0, tuning.RingSpread)
		local base = center + Vector3.new(math.cos(angle) * (half.X + pad), 0, math.sin(angle) * (half.Z + pad))
		base = Vector3.new(base.X, ground, base.Z)
		if style == "Hairs" then
			local height = rng:NextNumber(500, 850)
			local lean = CFrame.Angles(rng:NextNumber(-0.35, 0.35), 0, rng:NextNumber(-0.35, 0.35))
			local top = base + lean:VectorToWorldSpace(Vector3.new(0, height, 0))
			decor(
				MapKit.tube(
					folder,
					"VistaHair",
					base - Vector3.new(0, 20, 0),
					top,
					rng:NextNumber(26, 44),
					color,
					Enum.Material.SmoothPlastic
				)
			)
			if i % 2 == 0 then
				decor(
					MapKit.ball(
						folder,
						"VistaMound",
						rng:NextNumber(160, 280),
						base + Vector3.new(rng:NextNumber(-60, 60), -70, rng:NextNumber(-60, 60)),
						accent,
						Enum.Material.Sand
					)
				)
			end
		elseif style == "Gyri" then
			local length = rng:NextNumber(380, 700)
			local diameter = rng:NextNumber(110, 200)
			local yaw = angle + math.pi / 2 + rng:NextNumber(-0.4, 0.4)
			local dir = Vector3.new(math.cos(yaw), rng:NextNumber(-0.15, 0.15), math.sin(yaw))
			local mid = base + Vector3.new(0, rng:NextNumber(20, 160), 0)
			decor(
				MapKit.tube(
					folder,
					"VistaGyrus",
					mid - dir * length / 2,
					mid + dir * length / 2,
					diameter,
					color,
					Enum.Material.SmoothPlastic
				)
			)
			if i % 2 == 1 then
				local below = mid - Vector3.new(0, diameter * 0.55, 0)
				decor(
					MapKit.tube(
						folder,
						"VistaSulcus",
						below - dir * length * 0.45,
						below + dir * length * 0.45,
						diameter * 0.5,
						accent,
						Enum.Material.Sand
					)
				)
			end
		end
	end
	return folder
end

return MapKit
