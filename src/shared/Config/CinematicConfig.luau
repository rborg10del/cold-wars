--!strict
--[[
	CinematicConfig (ModuleScript, ReplicatedStorage.Shared.Config.CinematicConfig)

	Tunables for the stage-to-stage cinematics played by TransitionController:
	- Breach: during StageTransition the camera rushes down a tissue tunnel toward the
	  next stage and punches through a membrane (white flash) as the next map loads.
	- Flyover: at the start of each StageIntro the camera sweeps from high above the
	  attackers' side over the first objective and settles into first person.
	Both can be turned off per player with the "StageCinematics" setting and are
	skippable with any key or click (flyover only).
]]

local CinematicConfig = {}

CinematicConfig.Breach = {
	Enabled = true,
	SceneOrigin = Vector3.new(0, 6000, 6000), -- far from every map and from the host-defeat scene
	Radius = 22, -- tunnel radius (studs)
	RingSpacing = 14,
	RingSegments = 10,
	Length = 900, -- studs of tunnel the camera can travel
	StartSpeed = 30, -- studs/s
	EndSpeed = 260,
	Wobble = 2.2, -- studs of sideways sway
	RollDegrees = 25, -- total roll over the trip
	FovStart = 75,
	FovEnd = 110,
	TitleDelay = 2.4, -- seconds before the destination title shows (after the HUD banner)
	FlashTime = 0.35,
	MaxHold = 6, -- seconds to hold the flash if the next stage is late
	-- Tunnel tint per destination map (falls back to the map's ambience vein color).
	Colors = {
		NostrilStage = {
			Wall = Color3.fromRGB(214, 120, 128),
			Vein = Color3.fromRGB(150, 230, 120),
			Membrane = Color3.fromRGB(180, 255, 160),
		},
		LungStage = {
			Wall = Color3.fromRGB(236, 160, 172),
			Vein = Color3.fromRGB(150, 205, 255),
			Membrane = Color3.fromRGB(255, 210, 220),
		},
		BrainStage = {
			Wall = Color3.fromRGB(150, 110, 170),
			Vein = Color3.fromRGB(120, 220, 255),
			Membrane = Color3.fromRGB(170, 140, 255),
		},
	} :: { [string]: { Wall: Color3, Vein: Color3, Membrane: Color3 } },
}

CinematicConfig.Flyover = {
	Enabled = true,
	MaxDuration = 4.2, -- clamped to StageIntroTime - 0.8
	StartBack = 260, -- studs toward the attackers' side (+Z) from the first objective
	StartHeight = 150,
	MidHeight = 55,
	MidSide = 70,
	SettleTime = 0.9, -- last part of the flight blends into the first-person view
}

return CinematicConfig
