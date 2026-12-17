--!strict
--[[
	CombatFx (ModuleScript, StarterPlayerScripts.Client.Weapons.CombatFx)
	Helper (not auto-loaded). Every cosmetic combat effect, built from parts, lights and
	default ParticleEmitters (no texture/asset ids). All parts are CanQuery=false and live
	in workspace.ClientFx, which the weapon raycasts exclude.

		CombatFx.tracer(from, to, color, width)
		CombatFx.muzzleFlash(cframe, color, scale)
		CombatFx.impact(position, normal, color, flesh)
		CombatFx.explosion(position, radius, color, accent)
		CombatFx.zone(data, palette) -> cleans itself up after data.duration
		CombatFx.projectile(def, child) -> visual Part (caller moves/destroys it)
		CombatFx.palette(weaponId) -> { body, accent, glow }
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)

local CombatFx = {}

local fxFolder = Workspace:FindFirstChild("ClientFx") or Instance.new("Folder")
fxFolder.Name = "ClientFx"
fxFolder.Parent = Workspace
CombatFx.folder = fxFolder

local DEFAULT_PALETTE = {
	body = Color3.new(1, 1, 1),
	accent = Color3.fromRGB(255, 220, 120),
	glow = Color3.fromRGB(255, 240, 180),
}

function CombatFx.palette(weaponId: string?): { body: Color3, accent: Color3, glow: Color3 }
	local def = WeaponRegistry.get(weaponId)
	if def then
		return { body = def.visual.body, accent = def.visual.accent, glow = def.visual.glow }
	end
	return DEFAULT_PALETTE
end

local function fxPart(shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function fade(inst: Instance, time: number, props: { [string]: any })
	local tween = TweenService:Create(inst, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tween:Play()
end

local function emitter(parent: Instance, color: Color3, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.8
	e.Rate = 0
	e.Speed = NumberRange.new(10, 25)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Lifetime = NumberRange.new(0.2, 0.45)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Drag = 4
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

-- Budget guard: when many effects are alive, skip the optional ones (impacts, far tracers).
local MAX_FX = 350
function CombatFx.overBudget(): boolean
	return #fxFolder:GetChildren() > MAX_FX
end

-- True when a world position is close enough to the camera to be worth drawing.
function CombatFx.near(position: Vector3, maxDistance: number): boolean
	local cam = Workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - position).Magnitude <= maxDistance
end

function CombatFx.tracer(from: Vector3, to: Vector3, color: Color3, width: number?)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local w = width or 0.08
	local p = fxPart()
	p.Size = Vector3.new(w, w, length)
	p.CFrame = CFrame.lookAt((from + to) * 0.5, to)
	p.Color = color
	p.Transparency = 0.15
	p.Parent = fxFolder
	fade(p, 0.12, { Transparency = 1, Size = Vector3.new(w * 0.3, w * 0.3, length) })
	Debris:AddItem(p, 0.15)
end

function CombatFx.muzzleFlash(cf: CFrame, color: Color3, scale: number?)
	local s = scale or 1
	local p = fxPart(Enum.PartType.Ball)
	p.Size = Vector3.one * 0.35 * s
	p.CFrame = cf
	p.Color = color
	p.Transparency = 0.1
	p.Parent = fxFolder
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10 * s
	light.Brightness = 3
	light.Shadows = false
	light.Parent = p
	fade(p, 0.06, { Transparency = 1, Size = Vector3.one * 0.7 * s })
	fade(light, 0.06, { Brightness = 0 })
	Debris:AddItem(p, 0.08)
end

function CombatFx.impact(position: Vector3, normal: Vector3, color: Color3, flesh: boolean?)
	if CombatFx.overBudget() or not CombatFx.near(position, 300) then
		return
	end
	local p = fxPart()
	p.Size = Vector3.one * 0.1
	p.Transparency = 1
	p.CFrame = CFrame.lookAt(position, position + normal)
	p.Parent = fxFolder
	local e = emitter(p, color, {
		Speed = NumberRange.new(6, 16),
		SpreadAngle = Vector2.new(35, 35),
		EmissionDirection = Enum.NormalId.Front,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, if flesh then 0.35 else 0.2), NumberSequenceKeypoint.new(1, 0) }),
		Acceleration = Vector3.new(0, -40, 0),
	})
	e:Emit(if flesh then 10 else 6)
	-- small splat
	local splat = fxPart(Enum.PartType.Cylinder)
	splat.Size = Vector3.new(0.05, 0.4, 0.4)
	splat.CFrame = CFrame.lookAt(position + normal * 0.03, position + normal * 2) * CFrame.Angles(0, math.rad(90), 0)
	splat.Color = color
	splat.Transparency = 0.2
	splat.Parent = fxFolder
	fade(splat, 1.2, { Transparency = 1 })
	Debris:AddItem(splat, 1.3)
	Debris:AddItem(p, 0.6)
end

function CombatFx.explosion(position: Vector3, radius: number, color: Color3, accent: Color3?)
	local ball = fxPart(Enum.PartType.Ball)
	ball.Size = Vector3.one * 0.5
	ball.CFrame = CFrame.new(position)
	ball.Color = color
	ball.Transparency = 0.15
	ball.Parent = fxFolder
	fade(ball, 0.35, { Size = Vector3.one * radius * 2, Transparency = 1 })

	local ring = fxPart(Enum.PartType.Cylinder)
	ring.Size = Vector3.new(0.2, 1, 1)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = accent or color
	ring.Transparency = 0.3
	ring.Parent = fxFolder
	fade(ring, 0.45, { Size = Vector3.new(0.05, radius * 2.6, radius * 2.6), Transparency = 1 })

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = radius * 2.5
	light.Brightness = 6
	light.Parent = ball
	fade(light, 0.4, { Brightness = 0 })

	local e = emitter(ball, accent or color, {
		Speed = NumberRange.new(radius * 1.5, radius * 3),
		Lifetime = NumberRange.new(0.3, 0.7),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) }),
	})
	e:Emit(math.clamp(math.floor(radius * 3), 10, 60))
	Debris:AddItem(ball, 0.8)
	Debris:AddItem(ring, 0.5)
end

local ZONE_LOOKS: { [string]: { color: Color3, transparency: number, flat: boolean } } = {
	ToxicCloud = { color = Color3.fromRGB(120, 200, 60), transparency = 0.55, flat = false },
	AcidPool = { color = Color3.fromRGB(160, 255, 40), transparency = 0.35, flat = true },
	AntibioticHaze = { color = Color3.fromRGB(255, 170, 110), transparency = 0.7, flat = false },
	VitaminHaze = { color = Color3.fromRGB(255, 200, 60), transparency = 0.72, flat = false },
}

function CombatFx.zone(data: any)
	local look = ZONE_LOOKS[data.kind] or { color = Color3.fromRGB(200, 200, 200), transparency = 0.6, flat = false }
	local radius: number = data.radius
	local duration: number = data.duration
	local position: Vector3 = data.position
	local transparency = if data.blocksVision then 0.3 else look.transparency
	local parts: { BasePart } = {}

	if look.flat then
		local pool = fxPart(Enum.PartType.Cylinder)
		pool.Size = Vector3.new(0.3, 1, 1)
		pool.CFrame = CFrame.new(position - Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
		pool.Color = look.color
		pool.Transparency = transparency
		pool.Parent = fxFolder
		fade(pool, 0.3, { Size = Vector3.new(0.3, radius * 2, radius * 2) })
		local e = emitter(pool, look.color, {
			Rate = radius * 3,
			Speed = NumberRange.new(2, 5),
			SpreadAngle = Vector2.new(10, 10),
			Lifetime = NumberRange.new(0.5, 1),
			EmissionDirection = Enum.NormalId.Right,
		})
		e.Enabled = true
		table.insert(parts, pool)
	else
		local rng = Random.new(data.id or 1)
		for i = 1, 7 do
			local puff = fxPart(Enum.PartType.Ball)
			puff.Material = Enum.Material.SmoothPlastic
			local r = radius * (0.5 + rng:NextNumber() * 0.4)
			puff.Size = Vector3.one
			local offset = Vector3.new((rng:NextNumber() - 0.5) * radius, rng:NextNumber() * radius * 0.4, (rng:NextNumber() - 0.5) * radius)
			puff.CFrame = CFrame.new(position + offset)
			puff.Color = look.color:Lerp(Color3.new(1, 1, 1), rng:NextNumber() * 0.25)
			puff.Transparency = 1
			puff.Parent = fxFolder
			fade(puff, 0.5 + i * 0.05, { Size = Vector3.one * r * 2, Transparency = transparency })
			-- slow drift
			local drift = TweenService:Create(
				puff,
				TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
				{ CFrame = puff.CFrame + Vector3.new(0, radius * 0.15, 0) + offset * 0.15 }
			)
			drift:Play()
			table.insert(parts, puff)
		end
	end

	task.delay(math.max(duration - 0.6, 0), function()
		for _, p in parts do
			if p.Parent then
				fade(p, 0.6, { Transparency = 1 })
			end
		end
	end)
	for _, p in parts do
		Debris:AddItem(p, duration + 0.2)
	end
end

function CombatFx.projectile(weaponId: string, child: boolean?): Part
	local palette = CombatFx.palette(weaponId)
	local def = WeaponRegistry.get(weaponId)
	local isGrenade = def ~= nil and def.kind == "Throwable"
	local size = if child then 0.45 elseif isGrenade then 0.6 elseif def and def.category == "Cannon" then 1.4 else 0.7
	local p = fxPart(Enum.PartType.Ball)
	p.Size = Vector3.one * size
	p.Color = if isGrenade then palette.body else palette.glow
	p.Material = if isGrenade then Enum.Material.SmoothPlastic else Enum.Material.Neon
	p.Parent = fxFolder

	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.3, 0)
	a0.Parent = p
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -size * 0.3, 0)
	a1.Parent = p
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(palette.glow)
	trail.LightEmission = 1
	trail.Lifetime = if isGrenade then 0.25 else 0.18
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = p

	local light = Instance.new("PointLight")
	light.Color = palette.glow
	light.Range = size * 8
	light.Brightness = 2
	light.Parent = p
	return p
end

return CombatFx
