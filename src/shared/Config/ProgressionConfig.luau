--!strict
--[[
	ProgressionConfig (ModuleScript, ReplicatedStorage.Shared.Config.ProgressionConfig)
	XP rewards and the level curve. Progression rewards skill and participation;
	nothing here affects combat power (no pay-to-win).
]]

local ProgressionConfig = {
	DataStoreName = "ColdWarsProfiles_v1",
	AutosaveInterval = 120, -- seconds

	Xp = {
		Kill = 100,
		Assist = 50,
		ObjectiveCapture = 150, -- each attacker in the zone when it falls
		StageWin = 200, -- every member of the attacking team when a stage falls
		MatchWin = 500,
		MatchLoss = 150,
	},

	MaxLevel = 100,
}

-- XP needed to go from `level` to `level + 1`.
function ProgressionConfig.xpToNext(level: number): number
	return 1000 + (level - 1) * 250
end

return ProgressionConfig
