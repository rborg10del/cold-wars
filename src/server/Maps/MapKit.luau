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

local MapKit = {}

export type PartProps = { [string]: any }

function MapKit.part(parent: Instance, props: PartProps): BasePart
	local className = props.ClassName or "Part"
	local part = Instance.new(className) :: BasePart
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		if key ~= "ClassName" then
			(part :: any)[key] = value
		end
	end
	part.Parent = parent
	return part
end

function MapKit.block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): BasePart
	return MapKit.part(parent, {
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

function MapKit.wedge(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): BasePart
	return MapKit.part(parent, {
		ClassName = "WedgePart",
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

function MapKit.ball(parent: Instance, name: string, diameter: number, position: Vector3, color: Color3, material: Enum.Material?): BasePart
	return MapKit.part(parent, {
		Name = name,
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * diameter,
		CFrame = CFrame.new(position),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Cylinder whose axis runs from `a` to `b`.
function MapKit.tube(parent: Instance, name: string, a: Vector3, b: Vector3, diameter: number, color: Color3, material: Enum.Material?): BasePart
	local length = (b - a).Magnitude
	local mid = (a + b) / 2
	local look = CFrame.lookAt(mid, b, if math.abs((b - a).Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis)
	return MapKit.part(parent, {
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(length, diameter, diameter),
		-- Cylinder axis is X; rotate so X aligns with the look direction.
		CFrame = look * CFrame.Angles(0, math.pi / 2, 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Ramp between two points: `low` is the bottom edge center, `high` the top edge center.
-- Uses a WedgePart (its sloped face points toward the part's front, -Z, so the
-- tall side is at the back). If ramps ever appear reversed in Studio, fix it here only.
function MapKit.ramp(parent: Instance, name: string, low: Vector3, high: Vector3, width: number, color: Color3, material: Enum.Material?): BasePart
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
	local CollectionService = game:GetService("CollectionService")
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

return MapKit
