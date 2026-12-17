--!strict
--[[
	MovementController (ModuleScript, StarterPlayerScripts.Client.Controllers.MovementController)

	Client-side advanced movement. Runs every frame after input and the camera:
	- Momentum: keeps its own horizontal velocity and accelerates it toward the
	  input direction (ground accel/decel, sprint accel, turn accel, weak air
	  control that can't add speed). The Humanoid is driven with
	  WalkSpeed = |velocity| and Move(direction), so physics, slopes and
	  collisions stay Roblox-native.
	- Stances: Stand, Crouch (C/Ctrl tap), Prone (Z), Slide (C/Ctrl while sprinting).
	- Sprint (hold Shift / L3): forward-ish only, breaks crouch.
	- Jump with coyote time, input buffer, cooldown and slide-jump momentum carry.
	- Landing: hard landings slow you briefly and kick the camera.
	- Mantle (Space at a 1.8–7.5 stud ledge) and vault (fast over thin, low obstacles).
	- Lean (hold Q/E) while standing/crouching.
	The server (MovementService) validates stance and replicates it to others.

	Movement input comes from Roblox's ControlModule (keyboard, gamepad, touch);
	jump intent is read from Humanoid.Jump (which ControlModule sets) and cleared,
	so this controller decides when a jump actually happens.

	Public API (used by weapons, abilities, UI):
		MovementController:GetState(): State
		MovementController:SetSpeedMultiplier(source, multiplier | nil)
		MovementController:SetSprintBlocked(source, blocked)   -- e.g. while aiming/reloading
		MovementController:PressAction(action, began)           -- touch buttons: Crouch/Prone/Sprint/LeanLeft/LeanRight
		MovementController.StateChanged: Signal(state)          -- fires when stance/sprint/airborne change
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MovementConfig = require(Shared.Config.MovementConfig)
local Remotes = require(Shared.Net.Remotes)
local Signal = require(Shared.Util.Signal)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

export type Stance = "Stand" | "Crouch" | "Prone" | "Slide"

export type State = {
	Stance: Stance,
	IsSprinting: boolean,
	IsSliding: boolean,
	IsAirborne: boolean,
	IsMantling: boolean,
	IsVaulting: boolean,
	IsDiving: boolean,
	IsClimbing: boolean,
	Speed: number,
	Velocity: Vector3,
	Lean: number,
}

local MovementController = {
	Priority = 20,
	StateChanged = Signal.new(),
}

local C = MovementConfig

-- Character refs
local character: Model? = nil
local humanoid: Humanoid? = nil
local root: BasePart? = nil
local baseHipHeight = 2
local controls: any = nil -- legacy PlayerModule controls (PlayerScripts.PlayerModule), if present
local moveAction: InputAction? = nil -- new PlayerModule (StarterPlayer.PlayerModule, UseInputActionSystem)
local gamepadMove = Vector2.zero -- fallback thumbstick state

-- Simulation state
local stance: Stance = "Stand"
local velocity = Vector3.zero -- horizontal, world space
local sprinting = false
local grounded = true
local lastGroundedTime = 0
local lastJumpTime = -math.huge
local jumpBufferedAt = -math.huge
local jumpWasHeld = false
local fallSpeed = 0
local landingPenaltyUntil = 0
local stanceChangedAt = 0
local proneSettleUntil = 0

local slideDirection = Vector3.zero
local slideSpeed = 0
local slideStartedAt = 0
local slideEndedAt = -math.huge

local lean = 0
local leanInput = 0

local dive: { direction: Vector3, startedAt: number }? = nil
local lastDiveAt = -math.huge

local climb: { normal: Vector3 }? = nil
local climbReleasedAt = -math.huge

local mantle: {
	startCFrame: CFrame,
	topPosition: Vector3,
	endPosition: Vector3,
	duration: number,
	startedAt: number,
	exitVelocity: Vector3,
}? =
	nil

-- Inputs
local sprintHeld = false
local leanLeftHeld = false
local leanRightHeld = false

local speedMultipliers: { [string]: number } = {}
local sprintBlockers: { [string]: boolean } = {}

local lastSentPitch = math.huge
local lastSentLean = math.huge
local lastSentClimb = false
local lastLookSend = 0

local lastPublished = ""

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.RespectCanCollide = true

local function now(): number
	return os.clock()
end

local function expAlpha(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

local function moveTowards(current: Vector3, target: Vector3, maxDelta: number): Vector3
	local delta = target - current
	local distance = delta.Magnitude
	if distance <= maxDelta or distance < 1e-5 then
		return target
	end
	return current + delta / distance * maxDelta
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function camera(): any
	return Loader.get("CameraController")
end

local function yawCFrame(): CFrame
	local yaw = camera():GetLook()
	return CFrame.fromEulerAnglesYXZ(0, yaw, 0)
end

local function speedMultiplier(): number
	local m = 1
	for _, value in speedMultipliers do
		m *= value
	end
	if now() < landingPenaltyUntil then
		m *= C.LandingSpeedPenalty
	end
	return m
end

------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------

function MovementController:GetState(): State
	return {
		Stance = stance,
		IsSprinting = sprinting,
		IsSliding = stance == "Slide",
		IsAirborne = not grounded,
		IsMantling = mantle ~= nil,
		IsVaulting = mantle ~= nil and (mantle :: any).isVault == true,
		IsDiving = dive ~= nil,
		IsClimbing = climb ~= nil,
		Speed = velocity.Magnitude,
		Velocity = velocity, -- horizontal, world space
		Lean = lean,
	}
end

function MovementController:SetSpeedMultiplier(source: string, multiplier: number?)
	(speedMultipliers :: any)[source] = multiplier
end

function MovementController:SetSprintBlocked(source: string, blocked: boolean)
	(sprintBlockers :: any)[source] = if blocked then true else nil
end

------------------------------------------------------------------------
-- Stance
------------------------------------------------------------------------

local function feetY(): number
	assert(root and humanoid)
	return root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
end

-- True if there is room overhead to take the given stance.
local function hasClearance(target: Stance): boolean
	if not root or not humanoid or not character then
		return false
	end
	local neededHip = baseHipHeight + (C.HipOffset :: any)[target]
	local currentHip = humanoid.HipHeight
	local rise = neededHip - currentHip
	if rise <= 0.05 then
		return true
	end
	raycastParams.FilterDescendantsInstances = { character }
	-- Sweep a sphere from inside the body (the root, so it never starts inside a
	-- ceiling) up to where the head would be after standing up.
	local headClearance = root.Size.Y / 2 + 2.4 -- root top to head top for a standing R15
	local result =
		workspace:Spherecast(root.Position, 0.9, Vector3.new(0, rise + headClearance - 0.9, 0), raycastParams)
	return result == nil
end

local function applyHipHeight()
	if humanoid then
		humanoid.HipHeight = baseHipHeight + (C.HipOffset :: any)[stance]
	end
end

local function setStance(newStance: Stance, fromServer: boolean?)
	if stance == newStance then
		return
	end
	local previous = stance
	stance = newStance
	stanceChangedAt = now()
	applyHipHeight()

	if newStance == "Prone" then
		proneSettleUntil = now() + C.ProneEnterTime
	end
	if previous == "Slide" then
		slideEndedAt = now()
	end
	if newStance ~= "Stand" then
		sprinting = false
	end
	if newStance == "Slide" or newStance == "Prone" then
		leanInput = 0
	end

	if not fromServer then
		Remotes.event(Remotes.Names.StanceChanged):FireServer(newStance)
	end
end

local function tryStance(target: Stance): boolean
	if now() - stanceChangedAt < C.StanceChangeCooldown and target ~= "Slide" then
		return false
	end
	if not hasClearance(target) then
		return false
	end
	setStance(target)
	return true
end

local function startSlide(): boolean
	if stance ~= "Stand" and stance ~= "Crouch" then
		return false
	end
	if not grounded or now() - slideEndedAt < C.SlideCooldown then
		return false
	end
	local speed = velocity.Magnitude
	if speed < C.SlideMinEntrySpeed then
		return false
	end
	slideDirection = velocity.Unit
	slideSpeed = math.min(speed + C.SlideBoost, C.SlideMaxSpeed)
	slideStartedAt = now()
	setStance("Slide")
	return true
end

local function endSlide()
	if stance ~= "Slide" then
		return
	end
	-- Prefer standing back up if the player is still holding sprint and there's room.
	if sprintHeld and hasClearance("Stand") then
		setStance("Stand")
	else
		setStance("Crouch")
	end
	velocity = slideDirection * math.min(slideSpeed, C.SprintSpeed)
end

------------------------------------------------------------------------
-- Mantle / vault
------------------------------------------------------------------------

local function findLedge(forward: Vector3): (Vector3?, Vector3?, boolean)
	-- Returns (topPosition, landingPosition, isVault)
	if not root or not humanoid or not character then
		return nil, nil, false
	end
	raycastParams.FilterDescendantsInstances = { character }
	local feet = feetY()
	local origin = Vector3.new(root.Position.X, 0, root.Position.Z)

	-- 1. Is there a wall in front between knee and chest height?
	local wallHit: RaycastResult? = nil
	for _, height in { 1.0, 2.2, 3.6 } do
		local result =
			workspace:Raycast(origin + Vector3.new(0, feet + height, 0), forward * C.MantleReach, raycastParams)
		if result and result.Normal.Y < 0.5 then
			wallHit = result
			break
		end
	end
	if not wallHit then
		return nil, nil, false
	end

	-- 2. Find the top surface just past the wall face.
	local probe = flat(wallHit.Position) + forward * 0.9
	local topStart = Vector3.new(probe.X, feet + C.MantleMaxHeight + 0.6, probe.Z)
	local down = workspace:Raycast(topStart, Vector3.new(0, -(C.MantleMaxHeight + 0.6), 0), raycastParams)
	if not down or down.Normal.Y < 0.7 then
		return nil, nil, false
	end
	local ledgeHeight = down.Position.Y - feet
	if ledgeHeight < C.MantleMinHeight or ledgeHeight > C.MantleMaxHeight then
		return nil, nil, false
	end
	local top = down.Position

	-- 3. Vault: low and thin obstacle with floor on the far side.
	if ledgeHeight <= C.VaultMaxHeight and velocity.Magnitude >= C.WalkSpeed * 0.75 then
		local farProbe = flat(wallHit.Position) + forward * (C.VaultMaxThickness + 1.2)
		local farStart = Vector3.new(farProbe.X, top.Y + 0.5, farProbe.Z)
		local farDown = workspace:Raycast(farStart, Vector3.new(0, -(ledgeHeight + 3), 0), raycastParams)
		local blocked =
			workspace:Raycast(top + Vector3.new(0, 1.5, 0), forward * (C.VaultMaxThickness + 1.2), raycastParams)
		if farDown and farDown.Position.Y < top.Y - 1 and not blocked then
			return top, farDown.Position, true
		end
	end

	-- 4. Room to stand on top?
	local standHeight = baseHipHeight + root.Size.Y + 1.2
	local clearance = workspace:Spherecast(
		top + Vector3.new(0, 1.2, 0) - forward * 0.3,
		0.9,
		Vector3.new(0, standHeight - 1.2, 0),
		raycastParams
	)
	if clearance then
		return nil, nil, false
	end
	return top, nil, false
end

local function tryMantle(forwardOverride: Vector3?): boolean
	if mantle or stance == "Prone" or not root or not humanoid then
		return false
	end
	local forward = forwardOverride or yawCFrame().LookVector
	local top, landing, isVault = findLedge(forward)
	if not top then
		return false
	end

	local rootHeight = baseHipHeight + root.Size.Y / 2
	local endPosition: Vector3
	local exitVelocity: Vector3
	local duration: number
	if isVault and landing then
		endPosition = landing + Vector3.new(0, rootHeight, 0)
		exitVelocity = forward * math.max(C.VaultExitSpeed, velocity.Magnitude)
		duration = C.VaultTime
	else
		endPosition = top + forward * 1.2 + Vector3.new(0, rootHeight, 0)
		exitVelocity = forward * C.WalkSpeed * 0.5
		duration = C.MantleTime
	end

	if stance ~= "Stand" then
		setStance("Stand")
	end
	sprinting = false
	mantle = {
		startCFrame = root.CFrame,
		topPosition = top + Vector3.new(0, rootHeight, 0),
		endPosition = endPosition,
		duration = duration,
		startedAt = now(),
		exitVelocity = exitVelocity,
		isVault = isVault == true,
	}
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	return true
end

local function updateMantle(): boolean
	local m = mantle
	if not m or not root or not humanoid then
		return false
	end
	local t = math.clamp((now() - m.startedAt) / m.duration, 0, 1)
	local start = m.startCFrame.Position
	-- Two-phase path: rise to just above the ledge (fast), then move over it.
	local position: Vector3
	local riseEnd = 0.55
	if t < riseEnd then
		local a = t / riseEnd
		local eased = 1 - (1 - a) * (1 - a)
		local rise = Vector3.new(start.X, m.topPosition.Y + 0.4, start.Z)
		position = start:Lerp(rise, eased)
	else
		local a = (t - riseEnd) / (1 - riseEnd)
		local eased = a * a * (3 - 2 * a)
		local rise = Vector3.new(start.X, m.topPosition.Y + 0.4, start.Z)
		position = rise:Lerp(m.endPosition + Vector3.new(0, 0.2, 0), eased)
	end
	local rotation = m.startCFrame.Rotation
	root.CFrame = CFrame.new(position) * rotation
	root.AssemblyLinearVelocity = Vector3.zero

	if t >= 1 then
		mantle = nil
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		root.AssemblyLinearVelocity = m.exitVelocity
		velocity = flat(m.exitVelocity)
	end
	return true
end

------------------------------------------------------------------------
-- Contextual climbing (parts tagged "Climbable")
------------------------------------------------------------------------

-- Climbable wall straight ahead of the root along `direction`, if any.
local function findClimbable(origin: Vector3, direction: Vector3): RaycastResult?
	if not character then
		return nil
	end
	raycastParams.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(origin, direction * (C.ClimbReach + 1), raycastParams)
	if hit and math.abs(hit.Normal.Y) <= C.ClimbMaxNormalY and CollectionService:HasTag(hit.Instance, "Climbable") then
		return hit
	end
	return nil
end

local function startClimb(hit: RaycastResult)
	assert(humanoid and root)
	if stance ~= "Stand" then
		setStance("Stand")
	end
	sprinting = false
	dive = nil
	velocity = Vector3.zero
	climb = { normal = flat(hit.Normal).Unit }
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
end

local function stopClimb(exitVelocity: Vector3?)
	if not climb or not humanoid or not root then
		climb = nil
		return
	end
	climb = nil
	climbReleasedAt = now()
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	root.AssemblyLinearVelocity = exitVelocity or Vector3.zero
	velocity = flat(exitVelocity or Vector3.zero)
end

-- Move input in the legacy ControlModule convention (X = right, Z = back, magnitude <= 1).
-- Works with the legacy PlayerModule, the new InputAction PlayerModule, or neither
-- (keyboard WASD / arrows + left thumbstick fallback), so movement never hangs on it.
local function getMoveVector(): Vector3
	if controls then
		return controls:GetMoveVector()
	end
	if moveAction then
		local ok, state = pcall(function()
			return (moveAction :: any):GetState()
		end)
		if ok and typeof(state) == "Vector2" then
			return Vector3.new(state.X, 0, -state.Y)
		end
	end
	if UserInputService:GetFocusedTextBox() then
		return Vector3.zero
	end
	local x, z = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		z -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		z += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		x -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		x += 1
	end
	local keys = Vector3.new(x, 0, z)
	if keys.Magnitude > 0 then
		return keys.Unit
	end
	if gamepadMove.Magnitude > 0.2 then
		return Vector3.new(gamepadMove.X, 0, -gamepadMove.Y)
	end
	return Vector3.zero
end

-- Finds whichever default PlayerModule this place has (without blocking Start).
local function resolveControls()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local deadline = os.clock() + 10
	while os.clock() < deadline do
		local legacy = playerScripts:FindFirstChild("PlayerModule")
		if legacy and legacy:IsA("ModuleScript") then
			local ok, module = pcall(require, legacy)
			if ok and type(module) == "table" and module.GetControls then
				controls = module:GetControls()
				return
			end
		end
		local newModule = StarterPlayer:FindFirstChild("PlayerModule")
		if newModule then
			local action = newModule:FindFirstChild("MoveAction", true)
			if action and action:IsA("InputAction") then
				moveAction = action
				return
			end
		end
		task.wait(0.25)
	end
	warn("[MovementController] no default PlayerModule found; using built-in keyboard/gamepad input")
end

-- Returns true while climbing (the frame is fully handled).
local function updateClimb(dt: number, jumpPressed: boolean): boolean
	local c = climb
	if not c or not root or not humanoid then
		return false
	end
	local moveVector: Vector3 = getMoveVector()
	local into = -c.normal
	if jumpPressed then
		stopClimb(c.normal * C.ClimbJumpBack + Vector3.new(0, C.ClimbJumpUp, 0))
		return true
	end
	local vertical = -moveVector.Z -- forward input = up
	local side = moveVector.X
	local rate = if vertical >= 0 then C.ClimbSpeed else C.ClimbDownSpeed
	local tangent = c.normal:Cross(Vector3.yAxis) -- points to the climber's left when facing the wall
	local target = root.Position + Vector3.new(0, vertical * rate * dt, 0) - tangent * side * C.ClimbSideSpeed * dt

	-- Climbing down onto the floor ends the climb.
	if vertical < -0.1 then
		raycastParams.FilterDescendantsInstances = { character :: Model }
		local floor =
			workspace:Raycast(target, Vector3.new(0, -(humanoid.HipHeight + root.Size.Y / 2 + 0.3), 0), raycastParams)
		if floor then
			stopClimb(nil)
			return true
		end
	end

	local hit = findClimbable(target - into * 0.5, into)
	if not hit then
		-- Ran out of surface: at the top, mantle over; otherwise let go.
		if vertical > 0.1 and tryMantle(into) then
			climb = nil
			return true
		end
		stopClimb(nil)
		return true
	end
	c.normal = flat(hit.Normal).Unit
	local position = Vector3.new(hit.Position.X, target.Y, hit.Position.Z) + c.normal * C.ClimbStandOff
	root.CFrame = CFrame.lookAt(position, position - c.normal)
	root.AssemblyLinearVelocity = Vector3.zero
	-- Ledge within reach above the hands: mantle off the top.
	if vertical > 0.1 and tryMantle(-c.normal) then
		climb = nil
		return true
	end
	camera():SetMotionState({
		Stance = stance,
		HorizontalSpeed = math.abs(vertical) * rate * 0.6,
		LocalVelocity = Vector3.zero,
		Grounded = false,
		Sprinting = false,
		Lean = 0,
	})
	return true
end

------------------------------------------------------------------------
-- Tactical dive
------------------------------------------------------------------------

local function startDive(): boolean
	if not humanoid or not root or stance ~= "Stand" or not grounded or mantle or climb then
		return false
	end
	if now() - lastDiveAt < C.DiveCooldown or velocity.Magnitude < C.DiveMinSpeed then
		return false
	end
	local direction = velocity.Unit
	lastDiveAt = now()
	dive = { direction = direction, startedAt = now() }
	setStance("Prone")
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	velocity = direction * C.DiveSpeed
	root.AssemblyLinearVelocity = velocity + Vector3.new(0, C.DiveUpSpeed, 0)
	grounded = false
	return true
end

------------------------------------------------------------------------
-- Per-frame update
------------------------------------------------------------------------

local function readJumpIntent(): boolean
	-- ControlModule writes Humanoid.Jump from keyboard/gamepad/touch. We consume it.
	assert(humanoid)
	local held = humanoid.Jump
	humanoid.Jump = false
	local pressed = held and not jumpWasHeld
	jumpWasHeld = held
	return pressed
end

local function doJump()
	assert(humanoid and root)
	lastJumpTime = now()
	jumpBufferedAt = -math.huge
	if stance == "Slide" then
		velocity = slideDirection * slideSpeed * C.SlideJumpCarry
		setStance("Stand")
	elseif stance == "Crouch" then
		if not hasClearance("Stand") then
			return
		end
		setStance("Stand")
	end
	humanoid.Jump = true
end

local function publishState()
	local key = `{stance}|{sprinting}|{grounded}|{mantle ~= nil}|{dive ~= nil}|{climb ~= nil}`
	if key ~= lastPublished then
		lastPublished = key
		MovementController.StateChanged:Fire(MovementController:GetState())
	end
end

local function sendLook()
	local t = now()
	if t - lastLookSend < 1 / C.LookSendRate then
		return
	end
	local _, pitch = camera():GetLook()
	local climbing = climb ~= nil
	-- While climbing, keep sending: the server drops the Climbing flag when updates stop.
	if
		not climbing
		and climbing == lastSentClimb
		and math.abs(pitch - lastSentPitch) < 0.03
		and math.abs(lean - lastSentLean) < 0.05
	then
		return
	end
	lastLookSend = t
	lastSentPitch = pitch
	lastSentLean = lean
	lastSentClimb = climbing
	Remotes.unreliable(Remotes.Names.LookUpdate):FireServer(pitch, lean, climbing)
end

local function step(dt: number)
	if not humanoid or not root or not character then
		return
	end
	if humanoid.Health <= 0 then
		return
	end
	dt = math.min(dt, 0.1)
	local t = now()

	local jumpPressed = readJumpIntent()
	if jumpPressed then
		jumpBufferedAt = t
	end

	-- Mantling overrides everything.
	if updateMantle() then
		camera():SetMotionState({
			Stance = stance,
			HorizontalSpeed = 0,
			LocalVelocity = Vector3.zero,
			Grounded = false,
			Sprinting = false,
			Lean = 0,
		})
		publishState()
		return
	end

	if updateClimb(dt, jumpPressed) then
		jumpBufferedAt = -math.huge
		sendLook()
		publishState()
		return
	end

	-- Ground state and landing.
	local wasGrounded = grounded
	grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	local verticalVelocity = root.AssemblyLinearVelocity.Y
	if not grounded then
		fallSpeed = math.max(fallSpeed, -verticalVelocity)
	end
	if grounded then
		lastGroundedTime = t
		if not wasGrounded then
			if fallSpeed > C.LandingHardFall then
				landingPenaltyUntil = t + C.LandingPenaltyTime
			end
			if fallSpeed > 8 then
				camera():Land(fallSpeed)
			end
			fallSpeed = 0
			if dive and t - dive.startedAt > 0.1 then
				-- Belly landing: settle into prone while the ground bleeds off the momentum.
				dive = nil
				proneSettleUntil = t + C.DiveRecoverTime
				camera():Land(14)
			end
		end
	end

	-- Surface effects: floor parts can carry a "SpeedMultiplier" attribute (e.g. mucus = 0.6).
	if grounded then
		raycastParams.FilterDescendantsInstances = { character }
		local floorHit = workspace:Raycast(
			root.Position,
			Vector3.new(0, -(humanoid.HipHeight + root.Size.Y / 2 + 1), 0),
			raycastParams
		)
		local surface = floorHit and floorHit.Instance:GetAttribute("SpeedMultiplier")
		MovementController:SetSpeedMultiplier("Surface", if type(surface) == "number" then surface else nil)
	end

	-- Sliding off a ledge ends the slide.
	if stance == "Slide" and not grounded and t - slideStartedAt > 0.1 then
		velocity = slideDirection * slideSpeed
		setStance("Stand")
	end

	-- Input direction in world space (yaw only).
	local yawCF = yawCFrame()
	local moveVector: Vector3 = getMoveVector()
	if moveVector.Magnitude > 1 then
		moveVector = moveVector.Unit
	end
	local inputDir = yawCF:VectorToWorldSpace(moveVector)
	local hasInput = inputDir.Magnitude > 0.05

	-- Sprint: forward-ish input, standing (sprinting from crouch stands up).
	local forwardness = if hasInput then -moveVector.Unit.Z else 0
	local sprintAllowed = sprintHeld
		and hasInput
		and forwardness >= math.cos(math.rad(C.StrafeSprintAngle))
		and next(sprintBlockers) == nil
		and stance ~= "Prone"
		and stance ~= "Slide"
	if sprintAllowed and stance == "Crouch" and grounded then
		if not tryStance("Stand") then
			sprintAllowed = false
		end
	end
	sprinting = sprintAllowed and stance == "Stand"

	-- Lean (not while sprinting/sliding/prone/airborne).
	local canLean = (stance == "Stand" or stance == "Crouch") and not sprinting and grounded
	leanInput = if canLean then (if leanRightHeld then 1 else 0) - (if leanLeftHeld then 1 else 0) else 0
	lean += (leanInput - lean) * expAlpha(C.LeanSpeed, dt)
	if math.abs(lean) < 0.001 then
		lean = 0
	end

	-- Jumping (coyote time + buffer + cooldown). Mantle takes priority when a ledge is in front.
	local wantsJump = t - jumpBufferedAt <= C.JumpBuffer
	if wantsJump and dive then
		jumpBufferedAt = -math.huge
	elseif wantsJump then
		if stance == "Prone" then
			jumpBufferedAt = -math.huge
			tryStance("Crouch")
		elseif tryMantle() then
			jumpBufferedAt = -math.huge
			publishState()
			return
		elseif (grounded or t - lastGroundedTime <= C.CoyoteTime) and t - lastJumpTime >= C.JumpCooldown then
			doJump()
		end
	end

	-- Contextual climb: pushing forward into a climbable surface grabs it.
	if
		not dive
		and stance ~= "Slide"
		and stance ~= "Prone"
		and hasInput
		and forwardness > 0.7
		and t - climbReleasedAt > C.ClimbRegrabDelay
	then
		local hit = findClimbable(root.Position, yawCF.LookVector)
		if hit and -flat(hit.Normal).Unit:Dot(yawCF.LookVector) > 0.6 then
			startClimb(hit)
			publishState()
			return
		end
	end

	-- Horizontal velocity model.
	if stance == "Slide" then
		-- Slope: horizontal component of the floor normal points downhill.
		raycastParams.FilterDescendantsInstances = { character }
		local floor = workspace:Raycast(
			root.Position,
			Vector3.new(0, -(humanoid.HipHeight + root.Size.Y / 2 + 1.5), 0),
			raycastParams
		)
		local downhill = if floor then flat(floor.Normal):Dot(slideDirection) else 0
		slideSpeed += (downhill * C.SlideSlopeGain - C.SlideFriction) * dt
		slideSpeed = math.min(slideSpeed, C.SlideMaxSpeed)
		-- Gentle steering toward input.
		if hasInput then
			local angle = math.atan2(slideDirection:Cross(inputDir).Y, slideDirection:Dot(inputDir))
			local turn = math.clamp(angle, -C.SlideSteer * dt, C.SlideSteer * dt)
			slideDirection = CFrame.fromAxisAngle(Vector3.yAxis, turn):VectorToWorldSpace(slideDirection)
		end
		local downhillSlide = downhill > 0.15
		if slideSpeed < C.SlideMinSpeed or (t - slideStartedAt > C.SlideMaxDuration and not downhillSlide) then
			endSlide()
		else
			velocity = slideDirection * slideSpeed
		end
	end

	if stance ~= "Slide" then
		local topSpeed = if stance == "Prone"
			then C.ProneSpeed
			elseif stance == "Crouch" then C.CrouchSpeed
			elseif sprinting then C.SprintSpeed
			else C.WalkSpeed
		if moveVector.Z > 0.3 then
			topSpeed *= C.BackpedalMultiplier
		end
		topSpeed *= speedMultiplier()
		if stance == "Prone" and t < proneSettleUntil then
			topSpeed = 0
		end

		local desired = if hasInput then inputDir * topSpeed else Vector3.zero
		if grounded then
			local accel = if not hasInput then C.GroundDecel elseif sprinting then C.SprintAccel else C.GroundAccel
			-- Reversing direction gets extra bite so strafing feels responsive.
			if hasInput and velocity.Magnitude > 1 and velocity.Unit:Dot(inputDir) < 0 then
				accel = C.TurnAccel
			end
			-- Above top speed (e.g. after a slide): bleed off with decel, not accel.
			if velocity.Magnitude > topSpeed + 0.5 then
				accel = math.max(accel, C.GroundDecel * 0.6)
			end
			velocity = moveTowards(velocity, desired, accel * dt)
		else
			-- Air: steer toward input without gaining speed beyond what you had.
			local previousSpeed = velocity.Magnitude
			local airVelocity = moveTowards(velocity, desired, C.AirAccel * dt)
			local cap = math.max(previousSpeed, if hasInput then topSpeed * 0.6 else 0) + C.AirMaxSpeedGain
			if airVelocity.Magnitude > cap and airVelocity.Magnitude > 0 then
				airVelocity = airVelocity.Unit * cap
			end
			velocity = airVelocity
		end

		-- Collisions: if physics is moving us much slower than intended (wall), lose speed.
		local actual = flat(root.AssemblyLinearVelocity)
		if velocity.Magnitude > 4 and actual.Magnitude < velocity.Magnitude * 0.5 and grounded then
			velocity = velocity:Lerp(actual, 0.5)
		end

		-- Sprint + crouch press is handled in the input callback (slide); nothing here.
	end

	-- Dive flight: no air control until the belly landing.
	if dive and not grounded then
		velocity = dive.direction * C.DiveSpeed
	elseif dive and t - dive.startedAt > 0.9 then
		dive = nil -- landed without a detected touchdown frame (e.g. slope); fail safe
	end

	-- Drive the Humanoid.
	local speed = velocity.Magnitude
	if speed > 0.05 then
		humanoid.WalkSpeed = speed
		humanoid:Move(velocity / speed, false)
	else
		velocity = Vector3.zero
		humanoid.WalkSpeed = 0
		humanoid:Move(Vector3.zero, false)
	end

	-- Face the camera's yaw (first-person shooter style).
	local look = yawCF.LookVector
	root.CFrame = CFrame.lookAt(root.Position, root.Position + look)

	camera():SetMotionState({
		Stance = stance,
		HorizontalSpeed = flat(root.AssemblyLinearVelocity).Magnitude,
		LocalVelocity = yawCF:VectorToObjectSpace(velocity),
		Grounded = grounded,
		Sprinting = sprinting,
		Lean = lean,
	})

	sendLook()
	publishState()
end

------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------

local function onCrouch(_: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	if inputState ~= Enum.UserInputState.Begin or not humanoid or humanoid.Health <= 0 or mantle then
		return Enum.ContextActionResult.Pass
	end
	if climb then
		stopClimb(nil) -- crouch lets go of a climb
		return Enum.ContextActionResult.Sink
	end
	if stance == "Slide" then
		endSlide()
	elseif stance == "Crouch" then
		tryStance("Stand")
	elseif stance == "Prone" then
		tryStance("Crouch")
	elseif sprinting and grounded then
		if not startSlide() then
			tryStance("Crouch")
		end
	else
		tryStance("Crouch")
	end
	return Enum.ContextActionResult.Sink
end

local function onProne(_: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	if inputState ~= Enum.UserInputState.Begin or not humanoid or humanoid.Health <= 0 or mantle then
		return Enum.ContextActionResult.Pass
	end
	if stance == "Prone" then
		if not dive then
			tryStance("Crouch")
		end
	elseif sprinting and grounded and velocity.Magnitude >= C.DiveMinSpeed and now() - lastDiveAt >= C.DiveCooldown then
		startDive() -- tactical dive (flight handled in step)
	elseif grounded then
		-- Sliding into prone = dive-to-prone, keeps a little momentum.
		if stance == "Slide" then
			velocity = slideDirection * math.min(slideSpeed, 8)
		end
		tryStance("Prone")
	end
	return Enum.ContextActionResult.Sink
end

local function onSprint(_: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	sprintHeld = inputState == Enum.UserInputState.Begin
	return Enum.ContextActionResult.Pass
end

local function onLean(action: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	local held = inputState == Enum.UserInputState.Begin
	if action == "ColdWarsLeanLeft" then
		leanLeftHeld = held
	else
		leanRightHeld = held
	end
	return Enum.ContextActionResult.Pass
end

-- Touch / scripted input: same handlers as the keyboard bindings.
-- action: "Crouch" | "Prone" | "Sprint" | "LeanLeft" | "LeanRight"; began = pressed (true) or released (false).
function MovementController:PressAction(action: string, began: boolean)
	local state = if began then Enum.UserInputState.Begin else Enum.UserInputState.End
	if action == "Crouch" then
		onCrouch("ColdWarsCrouch", state)
	elseif action == "Prone" then
		onProne("ColdWarsProne", state)
	elseif action == "Sprint" then
		onSprint("ColdWarsSprint", state)
	elseif action == "LeanLeft" then
		onLean("ColdWarsLeanLeft", state)
	elseif action == "LeanRight" then
		onLean("ColdWarsLeanRight", state)
	end
end

------------------------------------------------------------------------
-- Character lifecycle
------------------------------------------------------------------------

local function onCharacter(newCharacter: Model)
	character = newCharacter
	humanoid = newCharacter:WaitForChild("Humanoid", 10) :: Humanoid?
	root = newCharacter:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root then
		return
	end

	-- The server stores the unmodified hip height; wait briefly for it.
	local base = humanoid:GetAttribute("BaseHipHeight")
	if type(base) ~= "number" then
		local deadline = os.clock() + 3
		repeat
			task.wait()
			base = humanoid:GetAttribute("BaseHipHeight")
		until type(base) == "number" or os.clock() > deadline
	end
	baseHipHeight = if type(base) == "number" then base else humanoid.HipHeight

	stance = "Stand"
	velocity = Vector3.zero
	sprinting = false
	mantle = nil
	dive = nil
	climb = nil
	lean = 0
	fallSpeed = 0
	humanoid.AutoRotate = false
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = C.JumpHeight
	-- Climbing ladders/trusses conflicts with mantling; keep it off for now.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
end

function MovementController:Init()
	ContextActionService:BindActionAtPriority(
		"ColdWarsCrouch",
		onCrouch,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.C,
		Enum.KeyCode.LeftControl,
		Enum.KeyCode.ButtonB
	)
	ContextActionService:BindActionAtPriority(
		"ColdWarsProne",
		onProne,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Z
	)
	ContextActionService:BindActionAtPriority(
		"ColdWarsSprint",
		onSprint,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.ButtonL3
	)
	ContextActionService:BindActionAtPriority(
		"ColdWarsLeanLeft",
		onLean,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Q
	)
	ContextActionService:BindActionAtPriority(
		"ColdWarsLeanRight",
		onLean,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.E
	)
end

function MovementController:Start()
	-- Server corrections (e.g. slide rejected → crouch). (Remotes wait on the client, so not in Init.)
	Remotes.event(Remotes.Names.StanceChanged).OnClientEvent:Connect(function(corrected: any)
		if type(corrected) == "string" and (C.HipOffset :: any)[corrected] ~= nil then
			setStance(corrected :: Stance, true)
		end
	end)

	-- Never block on the default PlayerModule: newer places keep it in StarterPlayer
	-- (InputAction system) and some have none at all; getMoveVector falls back.
	task.spawn(resolveControls)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			gamepadMove = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			gamepadMove = Vector2.zero
		end
	end)

	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)

	RunService:BindToRenderStep("ColdWarsMovement", Enum.RenderPriority.Character.Value, step)
end

return MovementController
