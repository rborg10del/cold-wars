--!strict
--[[
	CameraConfig (ModuleScript, ReplicatedStorage.Shared.Config.CameraConfig)
	Camera feel. Angles in degrees, distances in studs.
]]

local CameraConfig = {
	BaseFov = 80,
	SprintFovAdd = 6,
	SlideFovAdd = 10,
	FovSpeed = 8, -- 1/s blend rate

	-- Head bob (scaled by horizontal speed / sprint speed)
	BobFrequency = 1.55, -- cycles per stud travelled * speed factor
	BobVertical = 0.11,
	BobHorizontal = 0.07,
	BobRoll = 0.45,
	FollowGait = true, -- bob rides the procedural legs' phase (camera dips on each footfall)
	AccelPitch = 0.012, -- degrees of pitch per stud/s² of body-space Z accel (forward accel is −Z: nose dips when speeding up)
	AccelRoll = 0.01, -- degrees of roll per stud/s² of sideways acceleration
	TurnRoll = 0.35, -- degrees of roll per rad/s of turning
	MaxMomentumTilt = 1.6, -- degrees
	IdleBreath = 0.03, -- studs of vertical breathing sway when standing still
	IdleBreathRate = 0.22, -- breaths per second

	-- Strafe tilt
	StrafeTilt = 2.2, -- degrees of roll at full strafe speed
	TiltSpeed = 8,

	-- Landing kick (spring)
	LandKickPerSpeed = 0.06, -- degrees of pitch per stud/s of fall speed
	LandKickMax = 6,
	LandDipPerSpeed = 0.012, -- studs of camera dip per stud/s of fall speed
	LandDipMax = 0.6,
	SpringStiffness = 170,
	SpringDamping = 18,

	-- Stance eye offsets (added on top of hip-height change)
	StanceEyeOffset = {
		Stand = 0,
		Crouch = -0.2,
		Slide = -0.3,
		Prone = -0.6,
	},
	SlideRoll = 4, -- degrees of roll while sliding

	-- Debug third-person (V)
	ThirdPersonDistance = 9,
	ThirdPersonShoulder = Vector3.new(2.2, 0.6, 0),
}

return CameraConfig
