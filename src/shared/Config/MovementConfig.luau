--!strict
--[[
	MovementConfig (ModuleScript, ReplicatedStorage.Shared.Config.MovementConfig)

	Every movement tunable lives here. Speeds are studs/second, accelerations
	studs/second², times seconds, angles degrees. Used by the client
	MovementController (feel) and the server MovementService (validation).

	Feel guide:
	- Raise *Accel to make starts snappier, lower *Decel for more "slide-out".
	- AirAccel controls air strafing; keep it well below GroundAccel.
	- Slide distance ≈ SlideBoost + entry speed, bled off by SlideFriction.
]]

export type Stance = "Stand" | "Crouch" | "Prone" | "Slide"

local MovementConfig = {
	-- Top speeds
	WalkSpeed = 17,
	SprintSpeed = 26,
	CrouchSpeed = 9,
	ProneSpeed = 3.5,
	BackpedalMultiplier = 0.8, -- moving backwards is slower
	StrafeSprintAngle = 50, -- sprint only allowed within this angle of forward

	-- Acceleration model (applied to the horizontal velocity vector)
	GroundAccel = 95,
	GroundDecel = 120, -- when there is no input
	SprintAccel = 60, -- reaching sprint speed takes a moment
	TurnAccel = 160, -- extra accel applied against the current velocity when reversing
	AirAccel = 28,
	AirMaxSpeedGain = 0, -- air control can't add speed beyond the speed you took off with

	-- Jumping / landing
	JumpHeight = 6.8,
	JumpCooldown = 0.18,
	CoyoteTime = 0.12, -- can still jump this long after walking off a ledge
	JumpBuffer = 0.12, -- a jump pressed this long before landing still triggers
	LandingHardFall = 28, -- downward speed (studs/s) above which landing is "hard"
	LandingSpeedPenalty = 0.6, -- speed multiplier right after a hard landing
	LandingPenaltyTime = 0.25,

	-- Sliding
	SlideMinEntrySpeed = 19, -- must be at least this fast to start a slide
	SlideBoost = 9, -- speed added on slide start
	SlideMaxSpeed = 40,
	SlideFriction = 22, -- speed lost per second on flat ground
	SlideSlopeGain = 70, -- speed gained per second per unit of downhill slope
	SlideMinSpeed = 9, -- slide ends below this speed
	SlideMaxDuration = 1.3,
	SlideCooldown = 0.55,
	SlideSteer = 1.6, -- radians/s of steering while sliding
	SlideJumpCarry = 0.9, -- fraction of slide speed kept when jumping out of a slide

	-- Stance heights: offsets added to the character's base HipHeight
	HipOffset = {
		Stand = 0,
		Crouch = -0.9,
		Slide = -1.25,
		Prone = -1.6,
	} :: { [Stance]: number },
	StanceBlendSpeed = 12, -- how quickly the pose/camera move between stances (1/s)
	StanceChangeCooldown = 0.12,
	ProneEnterTime = 0.35, -- time spent dropping to prone (can't move during it)

	-- Mantle / vault
	MantleMinHeight = 1.8, -- ledge height above feet to trigger mantling
	MantleMaxHeight = 7.5,
	MantleReach = 3.2, -- how far in front of the character a ledge can be
	MantleTime = 0.42,
	VaultMaxHeight = 4.2, -- obstacles this low and thin are vaulted over instead
	VaultMaxThickness = 3.5,
	VaultTime = 0.38,
	VaultExitSpeed = 18,

	-- Tactical dive: press prone while sprinting. Launch forward, land on the belly (prone).
	DiveMinSpeed = 20, -- must be at least this fast (sprinting)
	DiveSpeed = 30, -- horizontal speed during the flight
	DiveUpSpeed = 34, -- vertical launch speed (gravity 210: ~0.32 s flight, ~2.7 studs up, ~10 studs forward)
	DiveRecoverTime = 0.45, -- prone settle after landing (no crawling yet)
	DiveCooldown = 1.2,

	-- Contextual climbing: walk into a part tagged "Climbable" (vines, tendrils) to climb it.
	ClimbSpeed = 11,
	ClimbDownSpeed = 14,
	ClimbSideSpeed = 6,
	ClimbReach = 2.4, -- how far in front of the root a climbable surface is detected
	ClimbStandOff = 1.3, -- root distance from the surface while climbing
	ClimbMaxNormalY = 0.5, -- surfaces steeper than this count as walls
	ClimbJumpBack = 16, -- jump off: speed away from the wall
	ClimbJumpUp = 20,
	ClimbRegrabDelay = 0.4, -- after letting go

	-- Lean
	LeanAngle = 14, -- camera roll / body tilt at full lean
	LeanOffset = 1.4, -- camera side offset in studs at full lean
	LeanSpeed = 9,

	-- Networking
	LookSendRate = 10, -- Hz cap for look/lean updates to the server

	-- Server validation
	ServerSpeedTolerance = 1.35, -- allowed ratio over max legitimate speed before flagging
	ServerStanceRateLimit = 12, -- stance requests per second before ignoring
}

-- Speed used for validation: the fastest legitimate horizontal speed.
MovementConfig.MaxLegitSpeed = MovementConfig.SlideMaxSpeed

return MovementConfig
