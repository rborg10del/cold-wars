--!strict
--[[
	CharacterPose (ModuleScript, ReplicatedStorage.Shared.Movement.CharacterPose)

	Procedural R15 pose layer driven by replicated character attributes:
		Stance  ("Stand" | "Crouch" | "Prone" | "Slide")
		Lean    (-1..1, left..right)
		LookPitch (radians, + = looking up)

	It edits Motor6D.C0 (not Transform), so it layers on top of whatever the
	Animator plays. The original C0 of each joint is stored by the server as the
	attribute "BaseC0" on the Motor6D when the character spawns.

	- Server: CharacterPose.apply(character, targets, 1) snaps the pose so the
	  server-side hitbox matches the stance (weapons raycast against these parts).
	- Client: CharacterPoseController blends toward targets every frame for
	  every visible character, so poses look smooth.
]]

local CharacterPose = {}

export type Offsets = { [string]: CFrame }

-- Motor name -> name of the part that contains it.
CharacterPose.Joints = ({
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	LeftHip = "LeftUpperLeg",
	RightHip = "RightUpperLeg",
	LeftKnee = "LeftLowerLeg",
	RightKnee = "RightLowerLeg",
	LeftShoulder = "LeftUpperArm",
	RightShoulder = "RightUpperArm",
} :: { [string]: string })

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
local HOLD_POSE: Offsets = {
	RightShoulder = A(1.45, 0, 0.25),
	LeftShoulder = A(1.35, 0, -0.55),
}
-- Aiming: weapon pulled up to the shoulder.
local AIM_POSE: Offsets = {
	RightShoulder = A(1.6, 0, 0.35),
	LeftShoulder = A(1.55, 0, -0.75),
}

-- Reloading: support hand drops to the magazine well.
local RELOAD_LEFT = A(0.7, 0, -0.3)

-- Returns the target offset per joint for the given state.
-- `holding` = a weapon is equipped (character attribute EquippedWeapon), `aiming` = attribute Aiming,
-- `reloading` = attribute Reloading.
function CharacterPose.compute(stance: string, lean: number, pitch: number, holding: boolean?, aiming: boolean?, reloading: boolean?): Offsets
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

export type Motors = { [string]: Motor6D }

-- Finds the R15 motors and their base C0. Returns nil if the rig is incomplete or
-- the server hasn't tagged BaseC0 yet.
function CharacterPose.getMotors(character: Model): (Motors?, { [string]: CFrame }?)
	local motors: Motors = {}
	local bases: { [string]: CFrame } = {}
	for joint, partName in CharacterPose.Joints do
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(joint)
		if not motor or not motor:IsA("Motor6D") then
			return nil, nil
		end
		local base = motor:GetAttribute("BaseC0")
		if typeof(base) ~= "CFrame" then
			return nil, nil
		end
		motors[joint] = motor
		bases[joint] = base
	end
	return motors, bases
end

-- Server: record the original C0s. Call once right after the character spawns.
function CharacterPose.tagBase(character: Model)
	for joint, partName in CharacterPose.Joints do
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(joint)
		if motor and motor:IsA("Motor6D") and motor:GetAttribute("BaseC0") == nil then
			motor:SetAttribute("BaseC0", motor.C0)
		end
	end
end

-- Writes base * offset into each motor's C0.
function CharacterPose.write(motors: Motors, bases: { [string]: CFrame }, offsets: Offsets)
	for joint, motor in motors do
		motor.C0 = bases[joint] * (offsets[joint] or I)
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
	phase: number, -- step cycle phase, radians (advance with CharacterPose.advancePhase)
	airborne: boolean,
	verticalVelocity: number,
	land: number, -- 0..1 landing squat amount
	sprint: number, -- 0..1
	holding: boolean,
	time: number, -- clock, for breathing
	climbing: boolean?, -- on a Climbable vine: hand-over-hand arms, stepping legs
}

-- Advances the step-cycle phase for a character moving at `speed`.
function CharacterPose.advancePhase(phase: number, speed: number, dt: number, tuning: any): number
	local rate = if speed > 0.5 then math.max(speed / tuning.StrideLength, tuning.MinStrideRate) else 0
	return (phase + dt * rate * 2 * math.pi) % (2 * math.pi)
end

-- Procedural locomotion layer: walk/run/sprint gait, crouch-walk, prone crawl,
-- airborne tuck, landing squat and idle breathing. Returns per-joint offsets
-- that are multiplied onto the (blended) stance pose before writing.
-- `tuning` is AnimationConfig.Procedural.
function CharacterPose.gait(input: GaitInput, tuning: any): Offsets
	local out: Offsets = {}
	local stance = input.stance
	if stance == "Slide" then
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
		if not input.holding then
			out.LeftShoulder = A(0.25, 0, -tuning.AirArmSpread)
			out.RightShoulder = A(0.25, 0, tuning.AirArmSpread)
		end
		return out
	end

	if stance == "Prone" then
		local crawl = math.clamp(input.speed / 3.5, 0, 1) * tuning.CrawlSwing
		out.LeftShoulder = A(s * crawl, 0, 0)
		out.RightShoulder = A(-s * crawl, 0, 0)
		out.LeftHip = A(0, 0, -math.max(0, -s) * crawl * 0.8) * A(-s * crawl * 0.4, 0, 0)
		out.RightHip = A(0, 0, math.max(0, s) * crawl * 0.8) * A(s * crawl * 0.4, 0, 0)
		out.LeftKnee = A(-math.max(0, -s) * crawl * 1.4, 0, 0)
		out.RightKnee = A(-math.max(0, s) * crawl * 1.4, 0, 0)
		return out
	end

	local scale = if stance == "Crouch" then tuning.CrouchStrideScale else 1
	local hipAmp = (tuning.HipSwing + tuning.SprintStrideBoost * input.sprint) * math.min(move, 1.15) * scale
	local kneeAmp = tuning.KneeBend * math.min(move, 1.15) * scale

	-- Legs: opposite phase; a leg bends its knee while swinging forward (c > 0 for left).
	out.LeftHip = A(s * hipAmp, 0, 0)
	out.RightHip = A(-s * hipAmp, 0, 0)
	out.LeftKnee = A(-math.max(0, c) * kneeAmp - 0.08 * move, 0, 0)
	out.RightKnee = A(-math.max(0, -c) * kneeAmp - 0.08 * move, 0, 0)

	-- Root: two bobs per cycle, forward lean with sprint, slight hip sway.
	local bob = math.abs(c) * tuning.Bob * math.min(move, 1.2) * scale
	local lean = -tuning.SprintLean * input.sprint - 0.05 * math.min(move, 1)
	local breath = math.sin(input.time * tuning.BreathRate * 2 * math.pi) * tuning.BreathAmount * (1 - math.min(move, 1))
	out.Root = CFrame.new(0, -bob, 0) * A(lean, s * 0.06 * move, 0)
	out.Waist = A(breath - lean * 0.3, -s * 0.1 * move, 0)

	-- Arms: counter-swing when empty-handed, small bob when holding a weapon.
	if input.holding then
		local armBob = tuning.HeldArmBob * math.min(move, 1.2)
		out.LeftShoulder = A(-math.abs(c) * armBob, 0, 0)
		out.RightShoulder = A(-math.abs(c) * armBob, 0, 0)
	else
		local arm = tuning.ArmSwing * math.min(move, 1.2) * (1 + 0.4 * input.sprint) * scale
		out.LeftShoulder = A(-s * arm, 0, -0.08)
		out.RightShoulder = A(s * arm, 0, 0.08)
	end

	-- Landing squat (decays in the controller).
	if input.land > 0 then
		local l = input.land
		out.Root = CFrame.new(0, -tuning.LandSquatDepth * l, 0) * A(-0.18 * l, 0, 0) * out.Root
		out.LeftHip = A(0.65 * l, 0, 0) * out.LeftHip
		out.RightHip = A(0.55 * l, 0, 0) * out.RightHip
		out.LeftKnee = A(-1.0 * l, 0, 0) * out.LeftKnee
		out.RightKnee = A(-0.9 * l, 0, 0) * out.RightKnee
	end
	return out
end

-- Writes base * stance * gait into each motor's C0.
function CharacterPose.writeLayered(motors: Motors, bases: { [string]: CFrame }, stance: Offsets, gait: Offsets)
	for joint, motor in motors do
		local g = gait[joint]
		local p = stance[joint] or I
		motor.C0 = bases[joint] * (if g then p * g else p)
	end
end

-- Client-only fallback for rigs the server never tagged (bots, decoys): reads
-- the current C0 as the base. Only safe before anything has posed the rig.
function CharacterPose.getMotorsUntagged(character: Model): (Motors?, { [string]: CFrame }?)
	local motors: Motors = {}
	local bases: { [string]: CFrame } = {}
	for joint, partName in CharacterPose.Joints do
		local part = character:FindFirstChild(partName)
		local motor = part and part:FindFirstChild(joint)
		if not motor or not motor:IsA("Motor6D") then
			return nil, nil
		end
		motors[joint] = motor
		local base = motor:GetAttribute("BaseC0")
		bases[joint] = if typeof(base) == "CFrame" then base else motor.C0
	end
	return motors, bases
end

return CharacterPose
