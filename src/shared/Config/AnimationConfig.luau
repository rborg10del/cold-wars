--!strict
--[[
	AnimationConfig (ModuleScript, ReplicatedStorage.Shared.Config.AnimationConfig)

	Animation clips for the locomotion blend tree (AnimationController) and the procedural
	fallback (CharacterPose.gait). Every slot is EMPTY until real animations are made and
	published in Studio (Avatar → Animation Editor → publish → paste "rbxassetid://<id>").
	Never invent ids. See docs/ANIMATION.md for how to make each clip.

	Per-STATE fallback: a movement state uses clips as soon as its required slots are filled
	(see AnimationConfig.States); every other state keeps the procedural pose. So clips can be
	added one at a time and each shows up immediately. Directional sets fall back to their
	forward clip (e.g. WalkL missing → WalkF plays for strafing, at its blend weight).

	Blend tree (local character; clips replicate to everyone through the Animator):
	  Idle ─ Walk{F,B,L,R} ─ Run{F,B,L,R} ─ Sprint      weights from speed + local direction
	  CrouchIdle ─ Crouch{F,B,L,R}                       idem
	  ProneIdle ─ ProneCrawl     Slide     Jump → Fall   Climb
	  One-shots (Action priority): Mantle, Vault, Dive, LandHard
	Weapon holds/reloads (upper body) are owned by the weapons system.
]]

local AnimationConfig = {}

AnimationConfig.Slots = {
	Idle = "",
	WalkF = "",
	WalkB = "",
	WalkL = "",
	WalkR = "",
	RunF = "",
	RunB = "",
	RunL = "",
	RunR = "",
	Sprint = "",
	CrouchIdle = "",
	CrouchF = "",
	CrouchB = "",
	CrouchL = "",
	CrouchR = "",
	ProneIdle = "",
	ProneCrawl = "",
	Slide = "",
	Jump = "",
	Fall = "",
	Climb = "",
	-- One-shots
	Mantle = "",
	Vault = "",
	Dive = "",
	LandHard = "",
} :: { [string]: string }

AnimationConfig.OneShots =
	{ Mantle = true, Vault = true, Dive = true, LandHard = true, Jump = true } :: { [string]: boolean }

-- Movement states and the slot that must exist for clips to take over that state.
AnimationConfig.States = {
	Idle = "Idle",
	Move = "WalkF", -- walk/run (Run* optional: Walk* stretch to run speed)
	Sprint = "Sprint",
	CrouchIdle = "CrouchIdle",
	CrouchMove = "CrouchF",
	ProneIdle = "ProneIdle",
	ProneMove = "ProneCrawl",
	Slide = "Slide",
	Air = "Fall",
	Climb = "Climb",
} :: { [string]: string }

-- Speed (studs/s) at which each moving clip plays at 1x (so feet don't slide).
AnimationConfig.ReferenceSpeed = {
	Walk = 12,
	Run = 17,
	Sprint = 26,
	Crouch = 9,
	ProneCrawl = 3.5,
	Climb = 11,
} :: { [string]: number }

-- Blend timing (seconds).
AnimationConfig.FadeTime = 0.18 -- default cross-fade between states
AnimationConfig.Transitions = {
	["Sprint>Slide"] = 0.1,
	["Slide>*"] = 0.25,
	["*>Air"] = 0.12,
	["Air>*"] = 0.08, -- landing is snappy
	["*>CrouchIdle"] = 0.2,
	["*>CrouchMove"] = 0.2,
	["*>ProneIdle"] = 0.35,
	["Idle>Move"] = 0.15,
	["Move>Idle"] = 0.25, -- natural stop
} :: { [string]: number }
AnimationConfig.WeightBlend = 10 -- 1/s smoothing of directional weights

function AnimationConfig.fade(from: string, to: string): number
	local t = AnimationConfig.Transitions
	return t[`{from}>{to}`] or t[`{from}>*`] or t[`*>{to}`] or AnimationConfig.FadeTime
end

-- True when clips exist for the given movement state (AnimationConfig.States).
function AnimationConfig.covers(state: string): boolean
	local slot = AnimationConfig.States[state]
	return slot ~= nil and AnimationConfig.Slots[slot] ~= ""
end

-- Which state a body is in (shared by AnimationController and CharacterPoseController).
function AnimationConfig.stateOf(
	stance: string,
	speed: number,
	sprinting: boolean,
	airborne: boolean,
	climbing: boolean
): string
	if climbing then
		return "Climb"
	elseif airborne then
		return "Air"
	elseif stance == "Slide" then
		return "Slide"
	elseif stance == "Prone" then
		return if speed > 0.5 then "ProneMove" else "ProneIdle"
	elseif stance == "Crouch" then
		return if speed > 0.5 then "CrouchMove" else "CrouchIdle"
	elseif speed < 0.5 then
		return "Idle"
	end
	return if sprinting then "Sprint" else "Move"
end

-- Kept for older callers: true when every state has clips (procedural gait fully replaced).
function AnimationConfig.hasFullLocomotion(): boolean
	for state in AnimationConfig.States do
		if not AnimationConfig.covers(state) then
			return false
		end
	end
	return true
end

-- Procedural locomotion (Shared/Movement/CharacterPose.gait). Used for every
-- character while the locomotion slots above are empty, so the stock Roblox
-- walk never shows. Angles are radians, distances studs.
AnimationConfig.Procedural = {
	StrideLength = 6.5, -- studs travelled per full step cycle (two steps)
	MinStrideRate = 0.9, -- cycles/s floor so slow walks still move the legs
	HipSwing = 0.62, -- thigh swing at walk speed
	KneeBend = 1.05, -- extra knee bend while a leg swings forward
	ArmSwing = 0.55, -- arm swing when no weapon is held
	HeldArmBob = 0.05, -- small bob on weapon-holding arms
	Bob = 0.14, -- root bob per step
	SprintLean = 0.22, -- forward torso lean at full sprint
	SprintStrideBoost = 0.35, -- extra hip swing at full sprint
	CrouchStrideScale = 0.55,
	CrawlSwing = 0.45, -- prone crawl arm/leg swing
	BreathRate = 1.4, -- idle breathing cycles/s
	BreathAmount = 0.025,
	AirTuckHip = 0.55, -- airborne legs tuck (rising) / reach (falling)
	AirTuckKnee = -0.9,
	AirArmSpread = 0.35,
	-- Directional stepping and momentum (overhaul)
	HipYawMax = 0.75, -- rad the lower body turns toward the travel direction (torso counter-turns)
	BackpedalAngle = 1.95, -- rad off forward beyond which the stride reverses (backpedal)
	StrafeStepScale = 0.75, -- sideways leg swing relative to the forward swing
	TurnStepSpeed = 4, -- turning on the spot steps like walking at turnRate × this studs/s
	TurnStepMin = 1.2, -- rad/s of turning on the spot before the feet shuffle
	AccelLean = 0.004, -- rad of forward lean per stud/s² of forward acceleration
	MaxMomentumLean = 0.2,
	AccelBank = 0.003, -- rad of roll per stud/s² of sideways acceleration
	TurnBank = 0.05, -- rad of roll per rad/s of turning while moving
	MaxBank = 0.2,
	SprintCarryTwist = 0.45, -- torso twist that carries the weapon across the body while sprinting
	WeightShift = 0.08, -- studs the hips drift between the feet while idle
	WeightShiftRate = 0.22, -- cycles/s
	MomentumSmoothing = 8,
	VelocitySmoothing = 14, -- 1/s, smoothing of the position-delta velocity
	MaxPoseVelocity = 250, -- studs/s; faster deltas are teleports and are ignored -- 1/s smoothing of the acceleration and turn rate used above
	ClimbCycleRate = 1.1, -- hand-over-hand cycles/s while climbing
	ClimbArmReach = 2.5, -- shoulder raise (rad) while climbing
	ClimbArmSwing = 0.45,
	ClimbLegLift = 0.7,
	LandSquatDepth = 0.45, -- root drop on a hard landing
	LandFullSpeed = 70, -- fall speed (studs/s) that gives a full landing squat
	LandMinSpeed = 18, -- falls slower than this don't squat
	LandRecover = 5, -- 1/s decay of the landing squat
	GroundProbe = 0.9, -- extra ray length below the feet for remote airborne checks
	GroundProbeInterval = 1 / 20, -- seconds between remote ground probes per body
	MaxPoseDistance = 220, -- beyond this, characters pose at a reduced rate
	FarPoseInterval = 0.15,
	GaitDistance = 160, -- beyond this, no gait (stance pose only)
}

return AnimationConfig
