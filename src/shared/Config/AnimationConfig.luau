--!strict
--[[
	AnimationConfig (ModuleScript, ReplicatedStorage.Shared.Config.AnimationConfig)

	Animation slots for the layered animation system (AnimationController).
	Every slot is EMPTY until real animations are made and uploaded in Studio
	(Avatar → Animation Editor → publish → copy the asset id here as
	"rbxassetid://<id>"). Never invent ids. Empty slots simply don't play, and the
	procedural gait layer (AnimationConfig.Procedural) is used instead; the stock R15
	Animate script is always removed.

	Layers (higher priority plays over lower):
		Locomotion (Core)   idle/walk/run/sprint/crouch*/prone*/slide/fall/land
		Action (Action)     mantle, vault, landing-hard
	Weapon holds/reloads are owned by the weapons system.
]]

local AnimationConfig = {}

AnimationConfig.Slots = {
	-- Locomotion
	Idle = "",
	Walk = "",
	Run = "",
	Sprint = "",
	CrouchIdle = "",
	CrouchWalk = "",
	ProneIdle = "",
	ProneCrawl = "",
	Slide = "",
	Fall = "",
	-- Actions
	Mantle = "",
	Vault = "",
	LandHard = "",
} :: { [string]: string }

-- Speed (studs/s) at which each moving clip plays at 1x.
AnimationConfig.ReferenceSpeed = {
	Walk = 17,
	Run = 17,
	Sprint = 26,
	CrouchWalk = 9,
	ProneCrawl = 3.5,
} :: { [string]: number }

AnimationConfig.FadeTime = 0.18

-- True when every locomotion slot needed to replace the stock Animate script is filled.
function AnimationConfig.hasFullLocomotion(): boolean
	for _, name in { "Idle", "Walk", "Sprint", "CrouchIdle", "CrouchWalk", "ProneIdle", "ProneCrawl", "Slide", "Fall" } do
		if AnimationConfig.Slots[name] == "" then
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
