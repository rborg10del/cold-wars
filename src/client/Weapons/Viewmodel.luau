--!strict
--[[
	Viewmodel (ModuleScript, StarterPlayerScripts.Client.Weapons.Viewmodel)
	Helper (not auto-loaded). The first-person weapon + arms, built from parts by
	Shared/Weapons/ModelBuilder and parented to the camera. Procedurally animated every
	frame with layered offsets (no animation assets needed):

		hip/ADS blend      Aim attachment is pulled onto the camera's center line
		sprint pose        weapon swings down/inward while sprinting, with a heavier run bob
		slide pose         weapon cants sideways and drops toward the hip while sliding
		airborne           weapon lifts with upward speed and sinks as you fall
		landing            spring dip + pitch scaled by fall speed (Viewmodel:Land)
		wall retract       weapon pulls back and tilts up when a wall is right in front
		bob                speed-scaled figure-eight, reduced while aiming
		sway               springs that lag behind mouse movement and strafing
		recoil kick        spring pushing the weapon back and up per shot
		reload / equip / inspect   curves driven by WeaponController
		charge             tremble while a cannon charges

	When real animations exist, replace the reload/equip/inspect curves with tracks on
	an AnimationController inside the viewmodel; the layering stays the same.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ModelBuilder = require(Shared.Weapons.ModelBuilder)
local Spring = require(Shared.Util.Spring)
local WeaponTypes = require(Shared.Weapons.WeaponTypes)

type WeaponDef = WeaponTypes.WeaponDef

local Viewmodel = {}
Viewmodel.__index = Viewmodel

export type Params = {
	ads: number, -- 0..1
	sprint: number, -- 0..1
	speed: number, -- 0..1 of sprint speed
	grounded: boolean,
	mouseDelta: Vector2,
	strafe: number, -- -1..1
	reload: number?, -- 0..1 progress, nil when not reloading
	equip: number, -- 0..1 (1 = fully raised)
	inspect: number?, -- 0..1 progress
	melee: number?, -- 0..1 quick-melee swing progress
	charge: number, -- 0..1
	stanceDrop: number, -- crouch/prone lowers the weapon a touch
	slide: boolean?, -- sliding
	verticalSpeed: number?, -- root Y velocity (studs/s) while airborne
	obstruct: number?, -- 0..1, how close a wall is in front of the camera
}

local HIP_OFFSET = CFrame.new(0.62, -0.62, -1.15)
local SPRINT_OFFSET = CFrame.new(-0.15, -0.25, 0.15) * CFrame.Angles(math.rad(-22), math.rad(38), math.rad(18))
local SLIDE_OFFSET = CFrame.new(-0.1, -0.18, 0.1) * CFrame.Angles(math.rad(-6), math.rad(8), math.rad(-32))
local OBSTRUCT_OFFSET = CFrame.new(0.05, -0.1, 0.55) * CFrame.Angles(math.rad(35), math.rad(-12), math.rad(8))
local ADS_DISTANCE = 1.05
-- How quickly the slide / airborne layers blend in and out (per second, exponential).
local BLEND_RATE = 10

local function setupParts(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
end

function Viewmodel.new(def: WeaponDef, faction: string, skinId: string?)
	local model = ModelBuilder.build(def, 1, skinId)
	model.Name = "Viewmodel"
	local handle = model.PrimaryPart :: BasePart
	setupParts(model)
	-- Parts under the Camera are not physically simulated, so welds would not carry them.
	-- Anchor everything and move it ourselves with BulkMoveTo from cached offsets.
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			table.insert(parts, d)
			table.insert(offsets, handle.CFrame:ToObjectSpace(d.CFrame))
		elseif d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end

	local arms = ModelBuilder.buildArms(faction)
	setupParts(arms)
	arms.Parent = model

	local aim = handle:FindFirstChild("Aim") :: Attachment
	local muzzle = handle:FindFirstChild("Muzzle") :: Attachment
	local leftGrip = handle:FindFirstChild("LeftGrip") :: Attachment
	local aimLocal = if aim then aim.Position else Vector3.new(0, 0.5, 0)

	local self = setmetatable({
		def = def,
		model = model,
		handle = handle,
		parts = parts,
		offsets = offsets,
		cframes = table.create(#parts) :: { CFrame },
		muzzle = muzzle,
		leftGrip = leftGrip,
		arms = arms,
		adsOffset = CFrame.new(Vector3.new(0, 0, -ADS_DISTANCE) - aimLocal),
		kick = Spring.new(220, 22), -- X: pitch, Y: yaw, Z: push back
		sway = Spring.new(120, 16),
		land = Spring.new(160, 14), -- X: pitch, Y: drop
		slideAlpha = 0,
		airAlpha = 0,
		obstructAlpha = 0,
		bobTime = 0,
		visible = true,
		lastCFrame = CFrame.identity,
	}, Viewmodel)
	model.Parent = Workspace.CurrentCamera
	return self
end

export type Viewmodel = typeof(Viewmodel.new(...))

function Viewmodel.Kick(self: Viewmodel, amount: number, ads: number)
	local scale = 1 - ads * 0.5
	self.kick:Impulse(Vector3.new(amount * 40 * scale, (math.random() - 0.5) * amount * 14, amount * 30 * scale))
end

-- Landing impact. fallSpeed in studs/s (positive); small hops do nothing.
function Viewmodel.Land(self: Viewmodel, fallSpeed: number, ads: number)
	local strength = math.clamp((fallSpeed - 18) / 60, 0, 1) * (1 - ads * 0.6)
	if strength > 0 then
		self.land:Impulse(Vector3.new(-strength * 30, -strength * 9, 0))
	end
end

function Viewmodel.SetVisible(self: Viewmodel, visible: boolean)
	if visible == self.visible then
		return
	end
	self.visible = visible
	for _, d in self.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

function Viewmodel.MuzzleCFrame(self: Viewmodel): CFrame
	return if self.muzzle then self.muzzle.WorldCFrame else self.handle.CFrame
end

-- Inspect keyframes: { time 0..1, offset (studs), rotation (degrees pitch, yaw, roll) }.
-- Rifles show the right side then roll to the left side; heavies heft and tilt to show
-- the top; pistols do a full spin; snipers tilt up along the scope.
type Pose = { number | Vector3 }
local REST: Pose = { 0, Vector3.zero, Vector3.zero }
local INSPECT_POSES: { [string]: { Pose } } = {
	Default = {
		REST,
		{ 0.25, Vector3.new(-0.25, 0.1, 0.1), Vector3.new(10, 55, 25) },
		{ 0.5, Vector3.new(-0.2, 0.15, 0.05), Vector3.new(15, 50, 25) },
		{ 0.75, Vector3.new(0.1, 0.05, 0.1), Vector3.new(5, -35, -40) },
		{ 1, Vector3.zero, Vector3.zero },
	},
	Heavy = {
		REST,
		{ 0.3, Vector3.new(-0.1, 0.25, 0.15), Vector3.new(25, 20, 10) },
		{ 0.65, Vector3.new(-0.15, 0.2, 0.1), Vector3.new(20, 40, 30) },
		{ 1, Vector3.zero, Vector3.zero },
	},
	Pistol = {
		REST,
		{ 0.25, Vector3.new(-0.15, 0.1, 0.1), Vector3.new(10, 45, 20) },
		{ 0.55, Vector3.new(-0.1, 0.2, 0.1), Vector3.new(10, 45, 380) },
		{ 0.8, Vector3.new(-0.05, 0.05, 0.05), Vector3.new(5, 15, 360) },
		{ 1, Vector3.zero, Vector3.new(0, 0, 360) },
	},
	Sniper = {
		REST,
		{ 0.35, Vector3.new(-0.2, 0.2, 0.2), Vector3.new(30, 35, 15) },
		{ 0.7, Vector3.new(-0.1, 0.1, 0.1), Vector3.new(5, 60, 30) },
		{ 1, Vector3.zero, Vector3.zero },
	},
}
local FAMILY = { LMG = "Heavy", Launcher = "Heavy", Cannon = "Heavy", Pistol = "Pistol", Sniper = "Sniper" }

local function inspectPose(category: string?, t: number): CFrame
	local poses = INSPECT_POSES[FAMILY[category or ""] or "Default"]
	for i = 2, #poses do
		local b = poses[i]
		if t <= (b[1] :: number) or i == #poses then
			local a = poses[i - 1]
			local ta, tb = a[1] :: number, b[1] :: number
			local u = math.clamp((t - ta) / math.max(tb - ta, 1e-3), 0, 1)
			u = u * u * (3 - 2 * u) -- smoothstep
			local pos = (a[2] :: Vector3):Lerp(b[2] :: Vector3, u)
			local rot = (a[3] :: Vector3):Lerp(b[3] :: Vector3, u)
			return CFrame.new(pos) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		end
	end
	return CFrame.identity
end

local function placeArm(arm: BasePart, cuff: BasePart, shoulder: Vector3, hand: Vector3)
	local length = (hand - shoulder).Magnitude
	arm.Size = Vector3.new(arm.Size.X, arm.Size.Y, math.max(length, 0.1))
	local cf = CFrame.lookAt((shoulder + hand) * 0.5, hand)
	arm.CFrame = cf
	cuff.CFrame = CFrame.lookAt(hand, hand + cf.LookVector) * CFrame.new(0, 0, 0.35)
end

function Viewmodel.Update(self: Viewmodel, dt: number, camera: CFrame, p: Params)
	-- sway springs follow mouse movement (weapon lags behind your aim) and strafing
	self.sway.Target = Vector3.new(
		math.clamp(-p.mouseDelta.Y * 0.012, -0.12, 0.12),
		math.clamp(-p.mouseDelta.X * 0.012, -0.12, 0.12),
		p.strafe * -0.06
	) * (1 - p.ads * 0.8)
	local sway = self.sway:Update(dt)
	local kick = self.kick:Update(dt)
	local land = self.land:Update(dt)
	local blend = 1 - math.exp(-BLEND_RATE * dt)
	self.slideAlpha += ((if p.slide then 1 else 0) - self.slideAlpha) * blend
	local airTarget = if p.grounded then 0 else math.clamp((p.verticalSpeed or 0) / 40, -1, 1)
	self.airAlpha += (airTarget - self.airAlpha) * blend
	self.obstructAlpha += ((p.obstruct or 0) - self.obstructAlpha) * blend

	-- bob
	local bobAmount = if p.grounded then p.speed else 0
	self.bobTime += dt * (6 + p.speed * 6)
	local bobScale = bobAmount * (1 - p.ads * 0.85) * (1 + p.sprint * 0.8) * (1 - self.slideAlpha)
	local run = p.sprint * (1 - p.ads)
	local bob = CFrame.new(
		math.sin(self.bobTime) * 0.04 * bobScale,
		-math.abs(math.cos(self.bobTime)) * 0.035 * bobScale,
		0
	) * CFrame.Angles(
		math.cos(self.bobTime * 2) * 0.02 * run * bobScale, -- sprint: weapon nods with each step
		math.sin(self.bobTime) * 0.04 * run * bobScale,
		math.sin(self.bobTime) * 0.03 * bobScale
	)

	local base = HIP_OFFSET:Lerp(self.adsOffset, p.ads)
	local cf = base
	if p.sprint > 0 then
		cf = cf * CFrame.new():Lerp(SPRINT_OFFSET, p.sprint * (1 - p.ads) * (1 - self.slideAlpha))
	end
	cf = CFrame.new(0, -p.stanceDrop * 0.06 * (1 - p.ads), 0) * cf
	if self.slideAlpha > 0.001 then
		cf = cf * CFrame.new():Lerp(SLIDE_OFFSET, self.slideAlpha * (1 - p.ads * 0.7))
	end
	-- airborne: rising lifts the weapon and tips the muzzle down; falling lets it float up
	local air = self.airAlpha * (1 - p.ads * 0.7)
	cf = CFrame.new(0, air * 0.06, 0) * CFrame.Angles(math.rad(-air * 6), 0, 0) * cf
	if self.obstructAlpha > 0.001 then
		cf = cf * CFrame.new():Lerp(OBSTRUCT_OFFSET, self.obstructAlpha)
	end
	-- landing dip
	cf = CFrame.new(0, land.Y * 0.01, 0) * CFrame.Angles(math.rad(land.X * 0.2), 0, 0) * cf

	-- reload: dip down, roll the weapon to expose the magazine, come back
	if p.reload then
		local a = math.sin(math.clamp(p.reload, 0, 1) * math.pi)
		cf = cf
			* CFrame.new(0, -0.3 * a, 0.1 * a)
			* CFrame.Angles(math.rad(-25) * a, math.rad(10) * a, math.rad(35) * a)
	end
	-- equip: rise from below
	if p.equip < 1 then
		local e = (1 - p.equip) ^ 2
		cf = CFrame.new(0, -1.1 * e, 0.3 * e) * CFrame.Angles(math.rad(-60) * e, 0, 0) * cf
	end
	-- quick melee: shove the weapon forward and across
	if p.melee then
		local m = math.clamp(p.melee, 0, 1)
		local a = if m < 0.3 then m / 0.3 else (1 - (m - 0.3) / 0.7) ^ 2
		cf = cf
			* CFrame.new(-0.35 * a, -0.1 * a, -0.9 * a)
			* CFrame.Angles(math.rad(-15) * a, math.rad(35) * a, math.rad(-50) * a)
	end
	-- inspect: keyframed per weapon family (INSPECT_POSES)
	if p.inspect then
		cf = cf * inspectPose(self.def.category, math.clamp(p.inspect, 0, 1))
	end
	-- charge tremble
	if p.charge > 0 then
		local t = os.clock() * 40
		cf = cf * CFrame.new(math.sin(t) * 0.006 * p.charge, math.cos(t * 1.3) * 0.006 * p.charge, 0)
	end

	cf = cf
		* bob
		* CFrame.new(0, 0, kick.Z * 0.01)
		* CFrame.Angles(math.rad(kick.X * 0.25 + sway.X * 20), math.rad(kick.Y * 0.25 + sway.Y * 20), sway.Z)

	local world = camera * cf
	for i, offset in self.offsets do
		self.cframes[i] = world * offset
	end
	Workspace:BulkMoveTo(self.parts, self.cframes, Enum.BulkMoveMode.FireCFrameChanged)
	self.lastCFrame = world

	-- arms: shoulders sit just off-screen below the camera
	local rightArm = self.arms:FindFirstChild("RightArm") :: BasePart?
	local leftArm = self.arms:FindFirstChild("LeftArm") :: BasePart?
	local rightCuff = self.arms:FindFirstChild("RightCuff") :: BasePart?
	local leftCuff = self.arms:FindFirstChild("LeftCuff") :: BasePart?
	if rightArm and rightCuff then
		placeArm(
			rightArm,
			rightCuff,
			(camera * CFrame.new(0.85, -1.35, 0.35)).Position,
			(world * CFrame.new(0, -0.1, 0.12)).Position
		)
	end
	if leftArm and leftCuff then
		local grip = if self.leftGrip then self.leftGrip.WorldPosition else (world * CFrame.new(0, 0, -0.9)).Position
		placeArm(leftArm, leftCuff, (camera * CFrame.new(-0.85, -1.35, 0.2)).Position, grip)
	end
end

function Viewmodel.Destroy(self: Viewmodel)
	self.model:Destroy()
end

return Viewmodel
