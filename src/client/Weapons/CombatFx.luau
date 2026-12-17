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
local VfxProfiles = require(Shared.Weapons.VfxProfiles)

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
-- Counted with ChildAdded/ChildRemoved so the check is O(1) and allocation-free.
local MAX_FX = 350
local liveFx = #fxFolder:GetChildren()
fxFolder.ChildAdded:Connect(function()
	liveFx += 1
end)
fxFolder.ChildRemoved:Connect(function()
	liveFx -= 1
end)
function CombatFx.overBudget(): boolean
	return liveFx > MAX_FX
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
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if flesh then 0.35 else 0.2),
			NumberSequenceKeypoint.new(1, 0),
		}),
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
			local offset = Vector3.new(
				(rng:NextNumber() - 0.5) * radius,
				rng:NextNumber() * radius * 0.4,
				(rng:NextNumber() - 0.5) * radius
			)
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

-- =====================================================================
-- Styled effects (per-weapon look from Shared/Weapons/VfxProfiles)
-- =====================================================================

local function debrisPart(
	shape: Enum.PartType,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local p = fxPart(shape)
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Transparency = transparency or 0
	p.Parent = fxFolder
	return p
end

-- Throws small parts outward from a point; each flies along a ballistic arc and fades.
local function shards(
	origin: Vector3,
	count: number,
	speed: number,
	make: (number) -> BasePart,
	life: number,
	gravity: number?
)
	local g = gravity or 60
	for i = 1, count do
		local part = make(i)
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8 + 0.2, math.random() - 0.5).Unit
		local v = dir * speed * (0.6 + math.random() * 0.6)
		local spin = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local start = os.clock()
		local base = part.CFrame
		task.spawn(function()
			while part.Parent do
				local t = os.clock() - start
				if t >= life then
					break
				end
				local pos = origin + v * t + Vector3.new(0, -0.5 * g * t * t, 0)
				part.CFrame = CFrame.new(pos) * (base - base.Position) * spin:Lerp(CFrame.identity, 1 - t / life)
				part.Transparency = math.min(1, (t / life) ^ 2 + ((part:GetAttribute("BaseT") :: number?) or 0))
				task.wait()
			end
			part:Destroy()
		end)
	end
end

local MUZZLES: { [string]: (CFrame, Color3, Color3) -> () } = {}

MUZZLES.Spark = function(cf, glow, _accent)
	CombatFx.muzzleFlash(cf, glow, 1)
end

MUZZLES.Burst = function(cf, glow, accent)
	CombatFx.muzzleFlash(cf, glow, 1.8)
	local cone = debrisPart(
		Enum.PartType.Block,
		Vector3.new(0.5, 0.5, 0.1),
		cf * CFrame.new(0, 0, -0.3),
		accent,
		Enum.Material.Neon,
		0.2
	)
	fade(cone, 0.08, { Size = Vector3.new(1.4, 1.4, 1.6), Transparency = 1 })
	Debris:AddItem(cone, 0.1)
end

MUZZLES.Squirt = function(cf, glow, accent)
	CombatFx.muzzleFlash(cf, glow, 0.7)
	-- a little jet of serum droplets
	for i = 1, 3 do
		local d = debrisPart(
			Enum.PartType.Ball,
			Vector3.one * (0.12 - i * 0.02),
			cf * CFrame.new(0, 0, -0.25 * i),
			accent,
			Enum.Material.Glass,
			0.2
		)
		fade(d, 0.12, {
			CFrame = cf * CFrame.new((math.random() - 0.5) * 0.3, (math.random() - 0.5) * 0.3, -0.8 - i * 0.4),
			Transparency = 1,
		})
		Debris:AddItem(d, 0.14)
	end
end

MUZZLES.Spores = function(cf, glow, accent)
	CombatFx.muzzleFlash(cf, glow, 0.6)
	if CombatFx.overBudget() then
		return
	end
	local puff = debrisPart(
		Enum.PartType.Ball,
		Vector3.one * 0.3,
		cf * CFrame.new(0, 0, -0.3),
		accent,
		Enum.Material.SmoothPlastic,
		0.4
	)
	fade(puff, 0.5, { Size = Vector3.one * 1.1, Transparency = 1, CFrame = cf * CFrame.new(0, 0.4, -1.2) })
	Debris:AddItem(puff, 0.55)
end

MUZZLES.Plasma = function(cf, glow, accent)
	CombatFx.muzzleFlash(cf, glow, 1.4)
	local ring = debrisPart(
		Enum.PartType.Cylinder,
		Vector3.new(0.05, 0.4, 0.4),
		cf * CFrame.new(0, 0, -0.2) * CFrame.Angles(0, math.rad(90), 0),
		accent,
		Enum.Material.Neon,
		0.1
	)
	fade(ring, 0.18, { Size = Vector3.new(0.02, 2.2, 2.2), Transparency = 1 })
	Debris:AddItem(ring, 0.2)
end

MUZZLES.Glob = function(cf, glow, accent)
	CombatFx.muzzleFlash(cf, glow, 0.8)
	local glob = debrisPart(
		Enum.PartType.Ball,
		Vector3.one * 0.35,
		cf * CFrame.new(0, 0, -0.2),
		accent,
		Enum.Material.SmoothPlastic,
		0.1
	)
	fade(glob, 0.15, { Size = Vector3.new(0.6, 0.5, 0.9), Transparency = 1, CFrame = cf * CFrame.new(0, -0.1, -0.7) })
	Debris:AddItem(glob, 0.17)
end

local TRACERS: { [string]: (Vector3, Vector3, Color3, number?) -> () } = {}

TRACERS.Line = function(from, to, color, width)
	CombatFx.tracer(from, to, color, width)
end

TRACERS.Beam = function(from, to, color, width)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local w = (width or 0.18) * 1.2
	local core = debrisPart(
		Enum.PartType.Block,
		Vector3.new(w, w, length),
		CFrame.lookAt((from + to) * 0.5, to),
		color,
		Enum.Material.Neon,
		0
	)
	local glow =
		debrisPart(Enum.PartType.Block, Vector3.new(w * 4, w * 4, length), core.CFrame, color, Enum.Material.Neon, 0.75)
	fade(core, 0.5, { Transparency = 1, Size = Vector3.new(w * 0.2, w * 0.2, length) })
	fade(glow, 0.7, { Transparency = 1, Size = Vector3.new(w * 6, w * 6, length) })
	Debris:AddItem(core, 0.55)
	Debris:AddItem(glow, 0.75)
end

TRACERS.Droplets = function(from, to, color, width)
	local dir = to - from
	local length = dir.Magnitude
	if length < 0.5 then
		return
	end
	-- a bright head that travels fast + a short faint line behind it
	CombatFx.tracer(from, to, color, (width or 0.08) * 0.5)
	local head = debrisPart(
		Enum.PartType.Ball,
		Vector3.one * (width or 0.08) * 3,
		CFrame.new(from),
		color,
		Enum.Material.Neon,
		0
	)
	local travel = math.min(length / 900, 0.12)
	fade(head, travel, { CFrame = CFrame.new(to) })
	Debris:AddItem(head, travel + 0.02)
end

TRACERS.Wobble = function(from, to, color, width)
	local dir = to - from
	local length = dir.Magnitude
	if length < 0.5 then
		return
	end
	local segments = math.clamp(math.floor(length / 12), 2, 8)
	local side = dir.Unit:Cross(Vector3.yAxis)
	if side.Magnitude < 1e-3 then
		side = Vector3.xAxis
	end
	side = side.Unit
	local phase = math.random() * math.pi * 2
	local prev = from
	for i = 1, segments do
		local t = i / segments
		local wobble = side * math.sin(phase + t * math.pi * 3) * 0.35 * (1 - t)
		local point = from + dir * t + wobble
		CombatFx.tracer(prev, point, color, width)
		prev = point
	end
end

TRACERS.None = function() end

local IMPACTS: { [string]: (Vector3, Vector3, Color3, Color3) -> () } = {}

IMPACTS.Spark = function(pos, normal, glow, _accent)
	CombatFx.impact(pos, normal, glow, false)
end

IMPACTS.Splash = function(pos, normal, glow, accent)
	CombatFx.impact(pos, normal, accent, false)
	if CombatFx.overBudget() then
		return
	end
	local ring = debrisPart(
		Enum.PartType.Cylinder,
		Vector3.new(0.05, 0.2, 0.2),
		CFrame.lookAt(pos + normal * 0.05, pos + normal * 2) * CFrame.Angles(0, math.rad(90), 0),
		glow,
		Enum.Material.Neon,
		0.2
	)
	fade(ring, 0.25, { Size = Vector3.new(0.02, 1.6, 1.6), Transparency = 1 })
	Debris:AddItem(ring, 0.3)
end

IMPACTS.Ooze = function(pos, normal, glow, accent)
	CombatFx.impact(pos, normal, glow, false)
	if CombatFx.overBudget() then
		return
	end
	local blob = debrisPart(
		Enum.PartType.Ball,
		Vector3.one * 0.3,
		CFrame.new(pos + normal * 0.1),
		accent,
		Enum.Material.SmoothPlastic,
		0.1
	)
	fade(blob, 1.5, {
		Size = Vector3.new(0.9, 0.9, 0.9),
		Transparency = 1,
		CFrame = CFrame.new(pos + normal * 0.05 - Vector3.new(0, 0.4, 0)),
	})
	Debris:AddItem(blob, 1.6)
end

IMPACTS.Spore = function(pos, normal, glow, accent)
	CombatFx.impact(pos, normal, glow, false)
	if CombatFx.overBudget() then
		return
	end
	local puff = debrisPart(
		Enum.PartType.Ball,
		Vector3.one * 0.4,
		CFrame.new(pos + normal * 0.3),
		accent,
		Enum.Material.SmoothPlastic,
		0.45
	)
	fade(
		puff,
		0.9,
		{ Size = Vector3.one * 1.8, Transparency = 1, CFrame = CFrame.new(pos + normal * 0.8 + Vector3.new(0, 0.6, 0)) }
	)
	Debris:AddItem(puff, 0.95)
end

IMPACTS.Antibody = function(pos, normal, glow, accent)
	CombatFx.impact(pos, normal, glow, false)
	if CombatFx.overBudget() then
		return
	end
	-- tiny Y-shaped antibody shards
	shards(pos + normal * 0.2, 3, 14, function()
		local y = debrisPart(
			Enum.PartType.Block,
			Vector3.new(0.06, 0.3, 0.06),
			CFrame.new(pos),
			accent,
			Enum.Material.Neon,
			0
		)
		return y
	end, 0.35, 40)
end

-- Plays the muzzle, tracer(s) and impact(s) for one shot.
-- endpoints[i] pairs with normals[i] (optional) and flesh[i] (optional: true when a character was hit).
function CombatFx.shot(
	weaponId: string,
	muzzle: CFrame,
	endpoints: { Vector3 },
	normals: { Vector3 }?,
	flesh: { boolean }?,
	roundIndex: number?
)
	local def = WeaponRegistry.get(weaponId)
	if not def then
		return
	end
	local profile = VfxProfiles[weaponId]
	local glow, accent = def.visual.glow, def.visual.accent;
	(MUZZLES[profile.muzzle] or MUZZLES.Spark)(muzzle, glow, accent)
	local every = profile.tracerEvery or 1
	local drawTracer = def.visual.tracer ~= false and ((roundIndex or 0) % every == 0)
	local tracer = TRACERS[profile.tracer] or TRACERS.Line
	local impact = IMPACTS[profile.impact] or IMPACTS.Spark
	local from = muzzle.Position
	for i, endpoint in endpoints do
		if drawTracer then
			tracer(from, endpoint, glow, def.visual.tracerWidth)
		end
		local normal = if normals and normals[i] then normals[i] else (from - endpoint).Unit
		if flesh and flesh[i] then
			CombatFx.impact(endpoint, normal, Color3.fromRGB(255, 80, 80), true)
		else
			impact(endpoint, normal, glow, accent)
		end
	end
end

local EXPLOSIONS: { [string]: (Vector3, number, Color3, Color3) -> () } = {}

EXPLOSIONS.Citrus = function(pos, radius, glow, accent)
	CombatFx.explosion(pos, radius, glow, accent)
	-- citrus segments flung outward
	shards(pos, 8, radius * 2.2, function(i)
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanQuery = false
		wedge.CanTouch = false
		wedge.CastShadow = false
		wedge.Size = Vector3.new(0.3, 1.2, 1.2)
		wedge.CFrame = CFrame.new(pos)
		wedge.Color = if i % 2 == 0 then Color3.fromRGB(255, 170, 30) else Color3.fromRGB(255, 225, 90)
		wedge.Material = Enum.Material.Neon
		wedge.Parent = fxFolder
		return wedge
	end, 0.8)
end

EXPLOSIONS.Toxic = function(pos, radius, glow, accent)
	CombatFx.explosion(pos, radius * 0.7, accent, glow)
end

EXPLOSIONS.Plasma = function(pos, radius, glow, accent)
	CombatFx.explosion(pos, radius, glow, accent)
	local core = debrisPart(
		Enum.PartType.Ball,
		Vector3.one * radius * 0.6,
		CFrame.new(pos),
		Color3.new(1, 1, 1),
		Enum.Material.Neon,
		0
	)
	fade(core, 0.2, { Size = Vector3.one * radius * 1.2, Transparency = 1 })
	Debris:AddItem(core, 0.25)
	for _, angle in { 0, 60, 120 } do
		local ring = debrisPart(
			Enum.PartType.Cylinder,
			Vector3.new(0.15, 1, 1),
			CFrame.new(pos) * CFrame.Angles(math.rad(angle), 0, math.rad(90)),
			glow,
			Enum.Material.Neon,
			0.2
		)
		fade(ring, 0.4, { Size = Vector3.new(0.05, radius * 2.4, radius * 2.4), Transparency = 1 })
		Debris:AddItem(ring, 0.45)
	end
end

EXPLOSIONS.Mutation = function(pos, radius, glow, accent)
	CombatFx.explosion(pos, radius, glow, accent)
	-- lumpy, uneven blobs: the payload is unstable
	for _ = 1, 6 do
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5) * radius
		local blob = debrisPart(
			Enum.PartType.Ball,
			Vector3.one,
			CFrame.new(pos + offset * 0.3),
			if math.random() < 0.5 then glow else accent,
			Enum.Material.Neon,
			0.2
		)
		fade(blob, 0.5, {
			Size = Vector3.one * radius * (0.4 + math.random() * 0.5),
			Transparency = 1,
			CFrame = CFrame.new(pos + offset),
		})
		Debris:AddItem(blob, 0.55)
	end
end

EXPLOSIONS.Antibiotic = function(pos, radius, glow, accent)
	CombatFx.explosion(pos, radius, glow, accent)
	-- capsule halves pop apart
	shards(pos, 2, radius * 1.5, function(i)
		return debrisPart(
			Enum.PartType.Ball,
			Vector3.new(0.6, 0.6, 0.6),
			CFrame.new(pos),
			if i == 1 then Color3.new(1, 1, 1) else accent,
			Enum.Material.SmoothPlastic,
			0
		)
	end, 0.9)
end

EXPLOSIONS.Acid = function(pos, radius, glow, accent)
	CombatFx.explosion(pos, radius, glow, accent)
	shards(pos, 6, radius * 1.6, function()
		return debrisPart(Enum.PartType.Ball, Vector3.one * 0.35, CFrame.new(pos), glow, Enum.Material.Neon, 0.1)
	end, 0.7, 90)
end

EXPLOSIONS.Replicate = function(pos, radius, glow, accent)
	CombatFx.explosion(pos, radius, glow, accent)
end

function CombatFx.explosionFor(weaponId: string, pos: Vector3, radius: number, child: boolean?)
	local def = WeaponRegistry.get(weaponId)
	local palette = CombatFx.palette(weaponId)
	if child or not def then
		CombatFx.explosion(pos, radius, palette.glow, palette.accent)
		return
	end
	local profile = VfxProfiles[weaponId]
	local fn = profile.explosion and EXPLOSIONS[profile.explosion] or nil
	if fn then
		fn(pos, radius, palette.glow, palette.accent)
	else
		CombatFx.explosion(pos, radius, palette.glow, palette.accent)
	end
end

--[[
	elimination(character, team)
	Team-specific death effect seen by everyone:
	  Immune   -> "cell lysis": the membrane tears into white translucent shards and the
	              purple-blue nucleus pops out as lobes
	  Pathogen -> "capsid burst": spike proteins fly off and green genetic material spills
]]
-- Faction ultimate burst: an expanding shell + ground ring sized to the ultimate's radius.
function CombatFx.ultimate(position: Vector3, radius: number, color: Color3, accent: Color3)
	if not CombatFx.near(position, 700) then
		return
	end
	local shell = fxPart(Enum.PartType.Ball)
	shell.Size = Vector3.one * 2
	shell.CFrame = CFrame.new(position)
	shell.Color = color
	shell.Material = Enum.Material.ForceField
	shell.Transparency = 0.1
	shell.Parent = fxFolder
	fade(shell, 0.6, { Size = Vector3.one * radius * 2, Transparency = 1 })
	Debris:AddItem(shell, 0.7)
	local ring = fxPart(Enum.PartType.Cylinder)
	ring.Size = Vector3.new(0.2, 2, 2)
	ring.CFrame = CFrame.new(position - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = accent
	ring.Transparency = 0.2
	ring.Parent = fxFolder
	fade(ring, 0.8, { Size = Vector3.new(0.2, radius * 2, radius * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.9)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = radius
	light.Brightness = 6
	light.Parent = shell
	CombatFx.explosion(position, math.min(radius * 0.4, 8), color, accent)
end

-- Quick melee: a short crescent arc in front of the attacker and, on a hit, a flesh
-- impact burst at the victim. Built from parts; neon arc fades in ~0.2 s.
function CombatFx.melee(attacker: Model, hitPosition: Vector3?, color: Color3, accent: Color3)
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not CombatFx.near(root.Position, 250) or CombatFx.overBudget() then
		return
	end
	local base = root.CFrame * CFrame.new(0, 0.8, -2.2)
	for i = -2, 2 do
		local seg = fxPart(Enum.PartType.Block)
		seg.Size = Vector3.new(0.9, 0.12, 0.25)
		seg.CFrame = base * CFrame.Angles(0, math.rad(i * 22), math.rad(-30)) * CFrame.new(0, 0, -0.6)
		seg.Color = if i == 0 then accent else color
		seg.Material = Enum.Material.Neon
		seg.Transparency = 0.15
		seg.Parent = fxFolder
		fade(seg, 0.2, { Transparency = 1, Size = Vector3.new(1.4, 0.05, 0.25) })
		Debris:AddItem(seg, 0.25)
	end
	if hitPosition then
		CombatFx.impact(hitPosition, (root.Position - hitPosition).Unit, accent, true)
	end
end

function CombatFx.elimination(character: Model, team: string?)
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")) :: BasePart?
	if not torso or not CombatFx.near(torso.Position, 400) then
		return
	end
	local pos = torso.Position
	if team == "Pathogen" then
		CombatFx.explosion(pos, 4, Color3.fromRGB(170, 255, 80), Color3.fromRGB(230, 70, 200))
		shards(pos, 10, 22, function()
			local spike = debrisPart(
				Enum.PartType.Cylinder,
				Vector3.new(0.9, 0.18, 0.18),
				CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
				Color3.fromRGB(230, 70, 200),
				Enum.Material.SmoothPlastic,
				0
			)
			return spike
		end, 0.9)
		local goo = debrisPart(
			Enum.PartType.Cylinder,
			Vector3.new(0.2, 1, 1),
			CFrame.new(pos - Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(140, 230, 60),
			Enum.Material.SmoothPlastic,
			0.2
		)
		fade(goo, 0.4, { Size = Vector3.new(0.1, 6, 6) })
		task.delay(3, function()
			fade(goo, 1, { Transparency = 1 })
		end)
		Debris:AddItem(goo, 4.2)
	else
		CombatFx.explosion(pos, 4, Color3.fromRGB(220, 235, 255), Color3.fromRGB(80, 150, 255))
		shards(pos, 9, 18, function()
			local shard = debrisPart(
				Enum.PartType.Block,
				Vector3.new(0.9, 0.7, 0.12),
				CFrame.new(pos),
				Color3.fromRGB(240, 245, 255),
				Enum.Material.Glass,
				0.35
			)
			shard:SetAttribute("BaseT", 0.35)
			return shard
		end, 1.0)
		shards(pos, 3, 10, function()
			return debrisPart(
				Enum.PartType.Ball,
				Vector3.one * 0.7,
				CFrame.new(pos),
				Color3.fromRGB(130, 80, 220),
				Enum.Material.SmoothPlastic,
				0
			)
		end, 1.2)
	end
end

return CombatFx
