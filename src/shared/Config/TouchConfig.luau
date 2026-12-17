--!strict
--[[
	TouchConfig (ModuleScript, ReplicatedStorage.Shared.Config.TouchConfig)

	Layout of the on-screen touch buttons (TouchControlsController). Positions
	are anchored at the button center, in scale of the screen, on the right side
	above Roblox's own jump button. Other systems (weapons) add their buttons
	through TouchControlsController:AddButton; their slots are reserved here so
	buttons never overlap.
]]

local TouchConfig = {}

TouchConfig.ButtonSize = 64 -- px, scaled by screen height / 720 (min 0.8x, max 1.4x)
TouchConfig.SmallButtonSize = 50

-- Reserved slots: name -> center position (scale X, scale Y).
TouchConfig.Slots = {
	-- Movement (foundation)
	Sprint = Vector2.new(0.70, 0.88),
	Crouch = Vector2.new(0.92, 0.56),
	Prone = Vector2.new(0.84, 0.50),
	LeanLeft = Vector2.new(0.70, 0.42),
	LeanRight = Vector2.new(0.78, 0.42),
	-- Weapons (weapons thread registers these)
	Fire = Vector2.new(0.80, 0.70),
	Aim = Vector2.new(0.92, 0.42),
	Reload = Vector2.new(0.70, 0.62),
	Grenade = Vector2.new(0.62, 0.78),
	Ability = Vector2.new(0.62, 0.66),
	Swap = Vector2.new(0.92, 0.30),
	Ultimate = Vector2.new(0.54, 0.72),
	Melee = Vector2.new(0.54, 0.60),
} :: { [string]: Vector2 }

-- Sprint is a toggle on touch; it switches off after standing still this long.
TouchConfig.SprintAutoOffDelay = 0.5

return TouchConfig
