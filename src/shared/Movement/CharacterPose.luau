--!strict
--[[
	CharacterPose (ModuleScript, ReplicatedStorage.Shared.Movement.CharacterPose)

	Procedural R15 pose layer driven by replicated character attributes:
		Stance  ("Stand" | "Crouch" | "Prone" | "Slide")
		Lean    (-1..1, left..right)
		LookPitch (radians, + = looking up)

	Two rig kinds are supported (Roblox's Avatar Joint Upgrade, "AJU", replaces R15
	Motor6Ds with AnimationConstraints; Phase 3 forces it on every game):
	- Motor6D rigs: it edits C0 (not Transform), so it layers on top of whatever the
	  Animator plays. The original C0 is stored by the server as attribute "BaseC0".
	- AnimationConstraint rigs: C0 cannot be set (it errors), so it writes Transform,
	  multiplied onto the Animator's Transform when clips are playing (`layered`).
	findJoint() returns either kind for a joint name; use it instead of IsA("Motor6D").

	- Server: CharacterPose.apply(character, targets, 1) snaps the pose so the
	  server-side hitbox matches the stance (weapons raycast against these parts).
	- Client: CharacterPoseController blends toward targets every frame for
	  every visible character, so poses look smooth.
]]

local CharacterPose = {}

export type Offsets = { [string]: CFrame }

-- Motor name -> name of the part that contains it.
CharacterPose.Joints = {
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	LeftHip = "LeftUpperLeg",
	RightHip = "RightUpperLeg",
	LeftKnee = "LeftLowerLeg",
	RightKnee = "RightLowerLeg",
	LeftShoulder = "LeftUpperArm",
	RightShoulder = "RightUpperArm",
	LeftElbow = "LeftLowerArm",
	RightElbow = "RightLowerArm",
	LeftAnkle = "LeftFoot",
	RightAnkle = "RightFoot",
} :: { [string]: string }

local A = CFrame.Angles
local I = CFrame.identity

local STANCE_POSES: { [string]: Offsets } = {
	Stand = {},
	Crouch = {
		Root = A(-0.3, 0, 0),
		Waist = A(0.12, 0, 0),
		LeftHip = A(1.05, 0, 0),
		LeftKnee = A(-1.55, 0, 0),
		RightHip = A(0.75, 0, 0),
		RightKnee = A(-1.3, 0, 0),
	},
	Slide = {
		Root = A(0.55, 0, 0),
		Waist = A(-0.35, 0, 0),
		LeftHip = A(1.35, 0, 0),
		LeftKnee = A(-0.15, 0, 0),
		RightHip = A(0.85, 0, 0.2),
		RightKnee = A(-1.65, 0, 0),
	},
	Prone = {
		Root = CFrame.new(0, -0.55, 0) * A(-1.5, 0, 0),
		Neck = A(1.05, 0, 0),
		LeftShoulder = A(2.5, 0, 0.15),
		RightShoulder = A(2.5, 0, -0.15),
	},
}

local LEAN_RADIANS = math.rad(14)

-- Arms raised in front of the chest to hold the third-person weapon model
-- (weapons thread welds "WeaponWorldModel" to UpperTorso at about (0.5, 0.15, -0.8)).
-- Elbows: +X bends the forearm forward/up.
local HOLD_POSE: Offsets = {
	RightShoulder = A(1.35, 0, 0.25),
	LeftShoulder = A(1.2, 0, -0.55),
	RightElbow = A(0.3, 0, 0),
	LeftElbow = A(0.45, 0, 0),
}
-- Aiming: weapon pulled up to the shoulder.
local AIM_POSE: Offsets = {
	RightShoulder = A(1.5, 0, 0.35),
	LeftShoulder = A(1.4, 0, -0.75),
	RightElbow = A(0.35, 0, 0),
	LeftElbow = A(0.55, 0, 0),
}

-- Reloading: support hand drops to the magazine well.
local RELOAD_LEFT = A(0.7, 0, -0.3)

-- Returns the target offset per joint for the given state.
-- `holding` = a weapon is equipped (character attribute EquippedWeapon), `aiming` = attribute Aiming,
-- `reloading` = attribute Reloading.
function CharacterPose.compute(
	stance: string,
	lean: number,
	pitch: number,
	holding: boolean?,
	aiming: boolean?,
	reloading: boolean?
): Offsets
	local base = STANCE_POSES[stance] or STANCE_POSES.Stand
	local out: Offsets = {}
	for joint in CharacterPose.Joints do
		out[joint] = base[joint] or I
	end
	if (holding or aiming) and stance ~= "Prone" then
		local arms = if aiming then AIM_POSE else HOLD_POSE
		for joint, offset in arms do
			out[joint] = offset
		end
		if reloading and not aiming then
			out.LeftShoulder = RELOAD_LEFT
		end
	end

	pitch = math.clamp(pitch, -1.3, 1.3)
	if stance == "Prone" then
		out.Neck = out.Neck * A(pitch * 0.5, 0, 0)
	else
		out.Waist = out.Waist * A(pitch * 0.45, 0, 0)
		out.Neck = out.Neck * A(pitch * 0.4, 0, 0)
		if lean ~= 0 then
			out.Root = out.Root * CFrame.new(lean * 0.35, 0, 0) * A(0, 0, -lean * LEAN_RADIANS)
		end
	end
	return out
end

-- A joint is a Motor6D (classic rig) or an AnimationConstraint (Avatar Joint Upgrade).
export type Motors = { [string]: Instance }

-- Finds the joint that drives `partName` in an R15 rig: the Motor6D or
-- AnimationConstraint named `joint` inside that part, else any AnimationConstraint in
-- the character whose Attachment1 sits on that part.
function CharacterPose.findJoint(character: Model, joint: string, partName: string): Instance?
	local part = character:FindFirstChild(partName)
	if not part then
		return nil
	end
	local direct = part:FindFirstChild(joint)
	if direct and (direct:IsA("Motor6D") or direct:IsA("AnimationConstraint")) then
		return direct
	end
	for _, d in character:GetDescendants() do
		if d:IsA("AnimationConstraint") then
			local a1 = d.Attachment1
			if a1 and a1.Parent == part then
				return d
			end
		end
	end
	return nil
end

-- Finds the R15 motors and their base C0. Returns nil if the rig is incomplete or
-- the server hasn't tagged BaseC0 yet.
function CharacterPose.getMotors(character: Model): (Motors?, { [string]: CFrame }?)
	local motors: Motors = {}
	local bases: { [string]: CFrame } = {}
	for joint, partName in CharacterPose.Joints do
		local motor = CharacterPose.findJoint(character, joint, partName)
		if not motor then
			return nil, nil
		end
		if motor:IsA("Motor6D") then
			local base = motor:GetAttribute("BaseC0")
			if typeof(base) ~= "CFrame" then
				return nil, nil
			end
			bases[joint] = base
		else
			bases[joint] = I -- AnimationConstraint: offsets go into Transform
		end
		motors[joint] = motor
	end
	return motors, bases
end

-- Server: record the original C0s. Call once right after the character spawns.
function CharacterPose.tagBase(character: Model)
	for joint, partName in CharacterPose.Joints do
		local motor = CharacterPose.findJoint(character, joint, partName)
		if motor and motor:IsA("Motor6D") and motor:GetAttribute("BaseC0") == nil then
			motor:SetAttribute("BaseC0", motor.C0)
		end
	end
end

-- Applies one joint's offset. Motor6D: C0 = base * offset. AnimationConstraint:
-- Transform = offset, or Animator's Transform * offset when clips are playing (layered).
local function setJoint(motor: Instance, base: CFrame, offset: CFrame, layered: boolean?)
	if motor:IsA("Motor6D") then
		motor.C0 = base * offset
	elseif motor:IsA("AnimationConstraint") then
		motor.Transform = if layered then motor.Transform * offset else offset
	end
end

-- Writes base * offset into each joint (see setJoint). `layered` = an Animator clip
-- owns the joints this frame (AnimationConstraint rigs multiply instead of replace).
function CharacterPose.write(motors: Motors, bases: { [string]: CFrame }, offsets: Offsets, layered: boolean?)
	for joint, motor in motors do
		setJoint(motor, bases[joint] or I, offsets[joint] or I, layered)
	end
end

-- Blends `current` toward `target` by alpha (0..1) in place and returns it.
function CharacterPose.blend(current: Offsets, target: Offsets, alpha: number): Offsets
	for joint, goal in target do
		local from = current[joint] or I
		current[joint] = from:Lerp(goal, alpha)
	end
	return current
end

export type GaitInput = {
	stance: string,
	speed: number, -- horizontal speed, studs/s
	moveX: number?, -- horizontal velocity in the body's frame: + = right ...
	moveZ: number?, -- ... + = forward. Both nil = treat as straight forward.
	accelX: number?, -- smoothed horizontal acceleration in the body's frame (studs/s²)
	accelZ: number?,
	turn: number?, -- yaw rate, rad/s, + = turning right
	phase: number, -- step cycle phase, radians (advance with CharacterPose.advancePhase)
	airborne: boolean,
	verticalVelocity: number,
	land: number, -- 0..1 landing squat amount
	sprint: number, -- 0..1
	holding: boolean,
	aiming: boolean?,
	time: number, -- clock, for breathing and idle weight shift
	climbing: boolean?, -- on a Climbable vine: hand-over-hand arms, stepping legs
}

-- Advances the step-cycle phase for a character moving at `speed` (or turning on the spot:
-- pass the turn rate so the feet shuffle).
function CharacterPose.advancePhase(phase: number, speed: number, dt: number, tuning: any, turn: number?): number
	local effective = math.max(speed, math.abs(turn or 0) * (tuning.TurnStepSpeed or 0))
	local rate = if effective > 0.5 then math.max(effective / tuning.StrideLength, tuning.MinStrideRate) else 0
	return (phase + dt * rate * 2 * math.pi) % (2 * math.pi)
end

-- Keeps a foot roughly level: undo most of the thigh + shin angle at the ankle, plus toe-off.
local function ankle(hip: number, knee: number, toe: number): CFrame
	return A(-(hip + knee) * 0.55 + toe, 0, 0)
end

-- Procedural locomotion layer (D12, overhaul D23). Returns per-joint offsets multiplied onto
-- the (blended) stance pose before writing:
-- - Directional stepping: the lower body yaws up to HipYawMax toward the travel direction and
--   the torso counter-rotates to keep the weapon on the aim; what's left of the direction is a
--   sideways step (strafe) or a reversed stride (backpedal), never the forward walk.
-- - Momentum: accelerating leans in, braking leans back, lateral acceleration and turning bank.
-- - Sprint carries the weapon across the body (torso twist) with a bigger, driving stride.
-- - Feet stay roughly level (ankles), elbows swing when empty-handed.
-- - Idle: breathing and a slow weight shift between the feet; turning on the spot shuffles.
-- - Airborne tuck/reach, landing squat, prone crawl, climbing.
-- `tuning` is AnimationConfig.Procedural.
function CharacterPose.gait(input: GaitInput, tuning: any): Offsets
	local out: Offsets = {}
	local stance = input.stance
	if stance == "Slide" then
		-- Slide: back leg tucked, front leg out (stance pose), arms brace with momentum.
		local brake = math.clamp(-(input.accelZ or 0) / 60, -1, 1)
		out.Root = A(0.06 * brake, 0, 0)
		out.LeftAnkle = A(0.5, 0, 0)
		out.RightAnkle = A(-0.3, 0, 0)
		return out
	end
	local s = math.sin(input.phase)
	local c = math.cos(input.phase)
	local move = math.clamp(input.speed / 17, 0, 1.3)

	if input.climbing then
		-- Hands reach up alternately; the opposite leg steps up with each pull.
		local reach, swing, lift = tuning.ClimbArmReach, tuning.ClimbArmSwing, tuning.ClimbLegLift
		out.LeftShoulder = A(reach + s * swing, 0, -0.15)
		out.RightShoulder = A(reach - s * swing, 0, 0.15)
		out.LeftElbow = A(0.5 - s * 0.4, 0, 0)
		out.RightElbow = A(0.5 + s * 0.4, 0, 0)
		out.LeftHip = A(lift * math.max(0, -s) + 0.25, 0, 0)
		out.RightHip = A(lift * math.max(0, s) + 0.25, 0, 0)
		out.LeftKnee = A(-(lift * 1.4) * math.max(0, -s) - 0.3, 0, 0)
		out.RightKnee = A(-(lift * 1.4) * math.max(0, s) - 0.3, 0, 0)
		out.Root = CFrame.new(0, 0, -0.4) * A(0.12, 0, 0) -- lean into the wall
		return out
	end

	if input.airborne then
		-- Rising: knees tucked. Falling: legs reach down for the ground.
		local rising = math.clamp(input.verticalVelocity / 40, -1, 1)
		local tuck = 0.5 + 0.5 * rising
		local hip = tuning.AirTuckHip * (0.35 + 0.65 * tuck)
		local knee = tuning.AirTuckKnee * (0.3 + 0.7 * tuck)
		out.LeftHip = A(hip * 1.1, 0, 0)
		out.RightHip = A(hip * 0.6, 0, 0)
		out.LeftKnee = A(knee * 1.1, 0, 0)
		out.RightKnee = A(knee * 0.7, 0, 0)
		out.LeftAnkle = A(-0.35 * tuck, 0, 0)
		out.RightAnkle = A(-0.2 * tuck, 0, 0)
		-- Carried momentum tilts the body a little.
		out.Root = A(-0.08 * math.clamp(input.speed / 26, 0, 1), 0, 0)
		if not input.holding then
			out.LeftShoulder = A(0.25 + 0.3 * (1 - tuck), 0, -tuning.AirArmSpread)
			out.RightShoulder = A(0.25 + 0.3 * (1 - tuck), 0, tuning.AirArmSpread)
			out.LeftElbow = A(0.4, 0, 0)
			out.RightElbow = A(0.4, 0, 0)
		end
		return out
	end

	if stance == "Prone" then
		local crawl = math.clamp(input.speed / 3.5, 0, 1) * tuning.CrawlSwing
		out.LeftShoulder = A(s * crawl, 0, 0)
		out.RightShoulder = A(-s * crawl, 0, 0)
		out.LeftElbow = A(0.9 + math.max(0, s) * crawl, 0, 0)
		out.RightElbow = A(0.9 + math.max(0, -s) * crawl, 0, 0)
		out.LeftHip = A(0, 0, -math.max(0, -s) * crawl * 0.8) * A(-s * crawl * 0.4, 0, 0)
		out.RightHip = A(0, 0, math.max(0, s) * crawl * 0.8) * A(s * crawl * 0.4, 0, 0)
		out.LeftKnee = A(-math.max(0, -s) * crawl * 1.4, 0, 0)
		out.RightKnee = A(-math.max(0, s) * crawl * 1.4, 0, 0)
		out.LeftAnkle = A(-0.9, 0, 0)
		out.RightAnkle = A(-0.9, 0, 0)
		return out
	end

	-- ── Direction ──
	local fwd, side = 1, 0
	local mx, mz = input.moveX, input.moveZ
	if mx and mz and input.speed > 0.3 then
		fwd, side = mz / input.speed, mx / input.speed
	end
	local angle = math.atan2(side, fwd) -- 0 forward, +pi/2 right, ±pi back
	local back = math.abs(angle) > tuning.BackpedalAngle
	local rel = if back then angle - math.pi * (if angle > 0 then 1 else -1) else angle
	local yawWeight = math.clamp(input.speed / 6, 0, 1)
	local hipYaw = math.clamp(rel, -tuning.HipYawMax, tuning.HipYawMax) * yawWeight
	local residual = rel - hipYaw
	local dirSign = if back then -1 else 1
	local legFwd = math.cos(residual) * dirSign
	local legSide = math.sin(residual) * tuning.StrafeStepScale

	-- Turning on the spot: small side shuffle toward the turn.
	local turn = input.turn or 0
	local shuffle = 0
	if input.speed < 1.5 then
		shuffle = math.clamp((math.abs(turn) - tuning.TurnStepMin) / 2, 0, 1)
		if shuffle > 0 then
			legFwd, legSide, dirSign = 0.2, if turn > 0 then 0.6 else -0.6, 1
		end
	end

	local scale = if stance == "Crouch" then tuning.CrouchStrideScale else 1
	local gaitAmount = math.max(math.min(move, 1.15), shuffle * 0.35)
	local hipAmp = (tuning.HipSwing + tuning.SprintStrideBoost * input.sprint) * gaitAmount * scale
	local kneeAmp = (tuning.KneeBend + 0.35 * input.sprint) * gaitAmount * scale

	-- Legs: opposite phase; a leg bends its knee during its recovery swing.
	local lHip = s * hipAmp * legFwd
	local rHip = -s * hipAmp * legFwd
	local lKnee = -math.max(0, c * dirSign) * kneeAmp - 0.08 * move
	local rKnee = -math.max(0, -c * dirSign) * kneeAmp - 0.08 * move
	out.LeftHip = A(lHip, 0, s * hipAmp * legSide)
	out.RightHip = A(rHip, 0, -s * hipAmp * legSide)
	out.LeftKnee = A(lKnee, 0, 0)
	out.RightKnee = A(rKnee, 0, 0)
	-- Toe-off as each foot leaves the ground.
	out.LeftAnkle = ankle(lHip, lKnee, -0.25 * math.max(0, -s) * gaitAmount)
	out.RightAnkle = ankle(rHip, rKnee, -0.25 * math.max(0, s) * gaitAmount)

	-- ── Body: bob, lean, momentum, banking ──
	local bob = math.abs(c) * tuning.Bob * math.min(move, 1.2) * scale
	local accelZ = input.accelZ or 0
	local accelX = input.accelX or 0
	local lean = -tuning.SprintLean * input.sprint
		- 0.05 * math.min(move, 1) * dirSign
		- math.clamp(accelZ * tuning.AccelLean, -tuning.MaxMomentumLean, tuning.MaxMomentumLean)
	local bank = math.clamp(
		-accelX * tuning.AccelBank - turn * math.min(move, 1) * tuning.TurnBank,
		-tuning.MaxBank,
		tuning.MaxBank
	)
	local idle = 1 - math.min(move, 1)
	local breath = math.sin(input.time * tuning.BreathRate * 2 * math.pi) * tuning.BreathAmount * idle
	-- Idle weight shift: hips drift over one foot then the other.
	local shift = math.sin(input.time * tuning.WeightShiftRate * 2 * math.pi) * tuning.WeightShift * idle
	out.Root = CFrame.new(shift, -bob, 0) * A(lean, -hipYaw + s * 0.06 * move * legFwd, bank - shift * 0.25)
	if idle > 0.5 and shuffle == 0 then
		out.LeftHip = out.LeftHip * A(0, 0, shift * 0.25)
		out.RightHip = out.RightHip * A(0, 0, shift * 0.25)
	end

	-- Torso: counter the hip yaw (keeps the weapon on target), counter-sway, sprint carry twist.
	local carry = if input.holding and not input.aiming then tuning.SprintCarryTwist * input.sprint else 0
	out.Waist = A(breath - lean * 0.3, hipYaw - s * 0.1 * move * legFwd + carry, -bank * 0.4 + shift * 0.2)
	out.Neck = A(-breath * 0.5, -carry * 0.8, bank * 0.3) -- head stays level and on the aim

	-- Arms: counter-swing with bent elbows when empty-handed, small bob when holding a weapon.
	if input.holding then
		local armBob = tuning.HeldArmBob * math.min(move, 1.2)
		out.LeftShoulder = A(-math.abs(c) * armBob, 0, 0)
		out.RightShoulder = A(-math.abs(c) * armBob, 0, 0)
	else
		local arm = tuning.ArmSwing * math.min(move, 1.2) * (1 + 0.4 * input.sprint) * scale
		out.LeftShoulder = A(-s * arm * legFwd, 0, -0.08)
		out.RightShoulder = A(s * arm * legFwd, 0, 0.08)
		local bend = 0.15 + 0.9 * input.sprint + 0.25 * math.min(move, 1)
		out.LeftElbow = A(bend + math.max(0, -s) * 0.3 * move, 0, 0)
		out.RightElbow = A(bend + math.max(0, s) * 0.3 * move, 0, 0)
	end

	-- Landing squat (decays in the controller).
	if input.land > 0 then
		local l = input.land
		out.Root = CFrame.new(0, -tuning.LandSquatDepth * l, 0) * A(-0.18 * l, 0, 0) * out.Root
		out.LeftHip = A(0.65 * l, 0, 0) * out.LeftHip
		out.RightHip = A(0.55 * l, 0, 0) * out.RightHip
		out.LeftKnee = A(-1.0 * l, 0, 0) * out.LeftKnee
		out.RightKnee = A(-0.9 * l, 0, 0) * out.RightKnee
		out.LeftAnkle = A(0.35 * l, 0, 0) * (out.LeftAnkle :: CFrame)
		out.RightAnkle = A(0.3 * l, 0, 0) * (out.RightAnkle :: CFrame)
	end
	return out
end

-- Writes base * stance * gait into each motor's C0.
function CharacterPose.writeLayered(motors: Motors, bases: { [string]: CFrame }, stance: Offsets, gait: Offsets)
	for joint, motor in motors do
		local g = gait[joint]
		local p = stance[joint] or I
		setJoint(motor, bases[joint] or I, if g then p * g else p, false)
	end
end

-- Client-only fallback for rigs the server never tagged (bots, decoys): reads
-- the current C0 as the base. Only safe before anything has posed the rig.
function CharacterPose.getMotorsUntagged(character: Model): (Motors?, { [string]: CFrame }?)
	local motors: Motors = {}
	local bases: { [string]: CFrame } = {}
	for joint, partName in CharacterPose.Joints do
		local motor = CharacterPose.findJoint(character, joint, partName)
		if not motor then
			return nil, nil
		end
		motors[joint] = motor
		if motor:IsA("Motor6D") then
			local base = motor:GetAttribute("BaseC0")
			bases[joint] = if typeof(base) == "CFrame" then base else motor.C0
		else
			bases[joint] = I
		end
	end
	return motors, bases
end

return CharacterPose
