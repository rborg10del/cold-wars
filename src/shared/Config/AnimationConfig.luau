--!strict
--[[
	AnimationConfig (ModuleScript, ReplicatedStorage.Shared.Config.AnimationConfig)

	Animation slots for the layered animation system (AnimationController).
	Every slot is EMPTY until real animations are made and uploaded in Studio
	(Avatar → Animation Editor → publish → copy the asset id here as
	"rbxassetid://<id>"). Never invent ids. Empty slots simply don't play, and the
	stock R15 Animate script + procedural poses are used instead.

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

return AnimationConfig
