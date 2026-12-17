--!strict
--[[
	CameraController (ModuleScript, StarterPlayerScripts.Client.Controllers.CameraController)

	Hybrid camera (see docs/DECISIONS.md D4): the local player sees through their
	eyes (custom scriptable first-person camera); every other player is seen as a
	full third-person body. A debug over-the-shoulder view is toggled with V.

	The camera owns look yaw/pitch, so recoil, sensitivity and FOV are all
	controlled in one place. Layers applied on top of the eye position:
	stance height blend, head bob, strafe tilt, landing kick/dip (spring),
	lean offset/roll, slide roll, sprint/slide FOV, visual kicks.

	Public API (used by MovementController and the weapons system):
		CameraController:GetLook(): (yaw, pitch)             -- radians
		CameraController:GetLookCFrame(): CFrame             -- eye position + look rotation (no effects)
		CameraController:IsFirstPerson(): boolean
		CameraController:AddRecoil(pitchDeg, yawDeg)          -- persistent aim change (negative = recover)
		CameraController:Kick(pitchDeg, yawDeg, rollDeg)      -- visual spring kick, returns to center
		CameraController:SetFovOverride(source, fov | nil)    -- lowest override wins; disables sprint FOV
		CameraController:SetSensitivityMultiplier(source, m | nil)
		CameraController:SetBaseFov(fov), CameraController:SetBobScale(0..1)   -- player settings
		CameraController:SetMouseUnlocked(source, unlocked)   -- for menus; any source unlocks
		CameraController:SetCinematic(active)                 -- cutscenes take over the camera
		CameraController:Land(fallSpeed)                      -- called by MovementController on landing
		CameraController:SetMotionState(state)                -- called by MovementController every frame
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local UserGameSettings = UserSettings():GetService("UserGameSettings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraConfig = require(Shared.Config.CameraConfig)
local MovementConfig = require(Shared.Config.MovementConfig)
local Spring = require(Shared.Util.Spring)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local CameraController = {
	Priority = 10,
}

export type MotionState = {
	Stance: string,
	HorizontalSpeed: number,
	LocalVelocity: Vector3, -- velocity in camera-yaw space (X = right, Z = back)
	Grounded: boolean,
	Sprinting: boolean,
	Lean: number, -- -1..1 smoothed
}

local MAX_PITCH = math.rad(85)
-- Radians per pixel, matching Roblox's default camera so the player's Camera Sensitivity setting feels the same.
local MOUSE_BASE = Vector2.new(0.002 * math.pi, 0.0015 * math.pi)
local GAMEPAD_RATE = 4.2 -- radians/second at full stick
local TOUCH_BASE = 0.006

local yaw = 0
local pitch = 0
local thirdPerson = false

local fovOverrides: { [string]: number } = {}
local sensitivityMultipliers: { [string]: number } = {}
local mouseUnlockSources: { [string]: boolean } = {}

local motion: MotionState = {
	Stance = "Stand",
	HorizontalSpeed = 0,
	LocalVelocity = Vector3.zero,
	Grounded = true,
	Sprinting = false,
	Lean = 0,
}

-- Smoothed effect state
local bobPhase = 0
local bobAmount = 0
local idleClock = 0
local tilt = 0
local fovCurrent = CameraConfig.BaseFov
local stanceEye = 0 -- smoothed stance eye offset (includes hip height blend)
local slideRoll = 0
local landSpring = Spring.new(CameraConfig.SpringStiffness, CameraConfig.SpringDamping) -- X = pitch deg, Y = dip studs
local kickSpring = Spring.new(CameraConfig.SpringStiffness * 1.3, CameraConfig.SpringDamping * 1.1) -- X pitch, Y yaw, Z roll (deg)

local cinematic = false

local gamepadLook = Vector2.zero
local characterParts: { BasePart } = {}

local function expAlpha(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

local function sensitivity(): number
	local multiplier = 1
	for _, m in sensitivityMultipliers do
		multiplier *= m
	end
	return multiplier
end

local function applyLookDelta(dx: number, dy: number)
	yaw -= dx
	pitch = math.clamp(pitch - dy, -MAX_PITCH, MAX_PITCH)
end

function CameraController:GetLook(): (number, number)
	return yaw, pitch
end

-- False during cutscenes too, so first-person-only visuals (the weapon viewmodel) hide.
function CameraController:IsFirstPerson(): boolean
	return not thirdPerson and not cinematic
end

function CameraController:AddRecoil(pitchDeg: number, yawDeg: number)
	pitch = math.clamp(pitch + math.rad(pitchDeg), -MAX_PITCH, MAX_PITCH)
	yaw += math.rad(yawDeg)
end

function CameraController:Kick(pitchDeg: number, yawDeg: number, rollDeg: number?)
	kickSpring:Impulse(Vector3.new(pitchDeg, yawDeg, rollDeg or 0) * 25)
end

function CameraController:SetFovOverride(source: string, fov: number?)
	(fovOverrides :: any)[source] = fov
end

-- Player settings (SettingsController): base field of view and head-bob strength.
local baseFov = CameraConfig.BaseFov
local bobScale = 1

function CameraController:SetBaseFov(fov: number)
	baseFov = fov
end

function CameraController:SetBobScale(scale: number)
	bobScale = scale
end

function CameraController:SetSensitivityMultiplier(source: string, multiplier: number?)
	(sensitivityMultipliers :: any)[source] = multiplier
end

function CameraController:SetMouseUnlocked(source: string, unlocked: boolean)
	(mouseUnlockSources :: any)[source] = if unlocked then true else nil
end

-- While true, this controller leaves workspace.CurrentCamera alone (cutscenes drive it).
function CameraController:SetCinematic(active: boolean)
	cinematic = active
	if active then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

function CameraController:SetMotionState(state: MotionState)
	motion = state
end

function CameraController:Land(fallSpeed: number)
	local kick = math.min(fallSpeed * CameraConfig.LandKickPerSpeed, CameraConfig.LandKickMax)
	local dip = math.min(fallSpeed * CameraConfig.LandDipPerSpeed, CameraConfig.LandDipMax)
	landSpring:Impulse(Vector3.new(-kick, -dip, 0) * 14)
end

local function getRig(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return character, humanoid, root
end

local function eyePosition(humanoid: Humanoid, root: BasePart, dt: number): Vector3
	-- Hip height changes instantly when the stance changes; blend the camera
	-- smoothly by compensating for the difference.
	local baseHip = humanoid:GetAttribute("BaseHipHeight")
	local actualHipOffset = if type(baseHip) == "number" then humanoid.HipHeight - baseHip else 0
	local target = actualHipOffset + ((CameraConfig.StanceEyeOffset :: any)[motion.Stance] or 0)
	stanceEye += (target - stanceEye) * expAlpha(MovementConfig.StanceBlendSpeed, dt)
	return root.Position + Vector3.new(0, 1.5 + stanceEye - actualHipOffset, 0)
end

function CameraController:GetLookCFrame(): CFrame
	local _, humanoid, root = getRig()
	local rotation = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	if humanoid and root then
		local baseHip = humanoid:GetAttribute("BaseHipHeight")
		local actualHipOffset = if type(baseHip) == "number" then humanoid.HipHeight - baseHip else 0
		return CFrame.new(root.Position + Vector3.new(0, 1.5 + stanceEye - actualHipOffset, 0)) * rotation
	end
	return workspace.CurrentCamera.CFrame
end

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

-- Moves `from` toward `to`, stopping short of walls.
local function clampedOffset(from: Vector3, to: Vector3, character: Model): Vector3
	raycastParams.FilterDescendantsInstances = { character }
	local direction = to - from
	if direction.Magnitude < 1e-3 then
		return to
	end
	local result = workspace:Raycast(from, direction + direction.Unit * 0.3, raycastParams)
	if result then
		return result.Position - direction.Unit * 0.3
	end
	return to
end

local function setLocalTransparency(value: number)
	for _, part in characterParts do
		part.LocalTransparencyModifier = value
	end
end

local function trackCharacter(character: Model)
	table.clear(characterParts)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(characterParts, descendant)
		end
	end
	character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("BasePart") then
			table.insert(characterParts, descendant)
		end
	end)
	-- Start looking the way the character faces.
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if root then
		local look = root.CFrame.LookVector
		yaw = math.atan2(-look.X, -look.Z)
		pitch = 0
	end
	stanceEye = 0
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	if cinematic then
		setLocalTransparency(0)
		return
	end

	-- Mouse lock
	local unlocked = next(mouseUnlockSources) ~= nil
	UserInputService.MouseBehavior = if unlocked then Enum.MouseBehavior.Default else Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = unlocked

	-- Gamepad look
	if gamepadLook.Magnitude > 0.15 then
		local rate = GAMEPAD_RATE * sensitivity() * dt
		applyLookDelta(gamepadLook.X * rate, -gamepadLook.Y * rate)
	end

	local character, humanoid, root = getRig()
	if not character or not humanoid or not root then
		return
	end

	local rotation = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)

	-- Death cam: orbit outside the body.
	if humanoid.Health <= 0 then
		local focus = root.Position + Vector3.new(0, 1, 0)
		local desired = focus - rotation.LookVector * 12 + Vector3.new(0, 2, 0)
		camera.CFrame = CFrame.lookAt(clampedOffset(focus, desired, character), focus)
		setLocalTransparency(0)
		return
	end

	local eye = eyePosition(humanoid, root, dt)

	-- Head bob, scaled by grounded speed.
	local speedFactor = math.clamp(motion.HorizontalSpeed / MovementConfig.SprintSpeed, 0, 1.2)
	local bobTarget = if motion.Grounded and motion.Stance ~= "Slide" then speedFactor * bobScale else 0
	bobAmount += (bobTarget - bobAmount) * expAlpha(10, dt)
	-- Head motion follows the body: the bob rides the gait phase of the procedural legs
	-- (CharacterPoseController), so the camera dips exactly on each footfall.
	local gait = if CameraConfig.FollowGait then Loader.get("CharacterPoseController"):GetLocalGait() else nil
	if gait then
		bobPhase = gait.phase
	else
		bobPhase += dt * motion.HorizontalSpeed * CameraConfig.BobFrequency * 0.5
	end
	local bobY = math.abs(math.sin(bobPhase)) * CameraConfig.BobVertical * bobAmount
	local bobX = math.sin(bobPhase) * CameraConfig.BobHorizontal * bobAmount
	local bobRoll = math.sin(bobPhase) * CameraConfig.BobRoll * bobAmount

	-- Momentum: pitch into acceleration, roll into turns and side acceleration; idle breathing.
	local momentumPitch, momentumRoll = 0, 0
	if gait then
		local mt = CameraConfig.MaxMomentumTilt
		momentumPitch = math.clamp(gait.accel.Z * CameraConfig.AccelPitch, -mt, mt)
		momentumRoll = math.clamp(-gait.accel.X * CameraConfig.AccelRoll - gait.turn * CameraConfig.TurnRoll, -mt, mt)
		momentumPitch *= bobScale
		momentumRoll *= bobScale
	end
	idleClock += dt
	local still = 1 - math.clamp(motion.HorizontalSpeed / 4, 0, 1)
	local breathY = math.sin(idleClock * CameraConfig.IdleBreathRate * 2 * math.pi)
		* CameraConfig.IdleBreath
		* still
		* bobScale

	-- Strafe tilt
	local strafe = math.clamp(motion.LocalVelocity.X / MovementConfig.WalkSpeed, -1, 1)
	tilt += (-strafe * CameraConfig.StrafeTilt - tilt) * expAlpha(CameraConfig.TiltSpeed, dt)

	-- Slide roll
	local slideTarget = if motion.Stance == "Slide" then CameraConfig.SlideRoll else 0
	slideRoll += (slideTarget - slideRoll) * expAlpha(8, dt)

	-- Springs
	local land = landSpring:Update(dt)
	local kick = kickSpring:Update(dt)

	-- Lean: sideways offset (clamped against walls) and roll.
	local leanRoll = -motion.Lean * MovementConfig.LeanAngle
	local yawOnly = CFrame.fromEulerAnglesYXZ(0, yaw, 0)
	local leanTarget = eye + yawOnly.RightVector * (motion.Lean * MovementConfig.LeanOffset)
	eye = clampedOffset(eye, leanTarget, character)

	local effects = CFrame.new(bobX, bobY + land.Y + breathY, 0)
		* CFrame.Angles(
			math.rad(land.X + kick.X + momentumPitch),
			math.rad(kick.Y),
			math.rad(tilt + bobRoll + leanRoll + slideRoll + kick.Z + momentumRoll)
		)

	if thirdPerson then
		local shoulder = rotation * CameraConfig.ThirdPersonShoulder
		local pivot = clampedOffset(eye, eye + shoulder, character)
		local desired = pivot - rotation.LookVector * CameraConfig.ThirdPersonDistance
		camera.CFrame = CFrame.new(clampedOffset(pivot, desired, character)) * rotation * effects
		setLocalTransparency(0)
	else
		camera.CFrame = CFrame.new(eye) * rotation * effects
		setLocalTransparency(1)
	end

	-- FOV: overrides (ADS/scopes) win; otherwise movement-based FOV.
	local targetFov = baseFov
	local override = nil
	for _, fov in fovOverrides do
		override = if override then math.min(override, fov) else fov
	end
	if override then
		targetFov = override
	elseif motion.Stance == "Slide" then
		targetFov += CameraConfig.SlideFovAdd
	elseif motion.Sprinting then
		targetFov += CameraConfig.SprintFovAdd
	end
	fovCurrent += (targetFov - fovCurrent) * expAlpha(CameraConfig.FovSpeed, dt)
	camera.FieldOfView = fovCurrent
end

function CameraController:Init()
	player.CameraMode = Enum.CameraMode.Classic
	UserInputService.MouseIconEnabled = false

	UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if next(mouseUnlockSources) ~= nil then
				return
			end
			local scale = MOUSE_BASE * UserGameSettings.MouseSensitivity * sensitivity()
			applyLookDelta(input.Delta.X * scale.X, input.Delta.Y * scale.Y)
		elseif input.UserInputType == Enum.UserInputType.Touch and not processed then
			local scale = TOUCH_BASE * sensitivity()
			applyLookDelta(input.Delta.X * scale, input.Delta.Y * scale)
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			gamepadLook = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			gamepadLook = Vector2.zero
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.V then
			thirdPerson = not thirdPerson
		end
	end)
end

function CameraController:Start()
	if player.Character then
		task.spawn(trackCharacter, player.Character)
	end
	player.CharacterAdded:Connect(trackCharacter)
	RunService:BindToRenderStep("ColdWarsCamera", Enum.RenderPriority.Camera.Value + 1, step)
end

return CameraController
