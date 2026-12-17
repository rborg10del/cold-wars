--!strict
--[[
	GameConfig (ModuleScript, ReplicatedStorage.Shared.Config.GameConfig)
	Match-level tunables: respawn, spawn protection, round timings.
]]

local GameConfig = {
	RespawnTime = 4, -- seconds between death and respawn
	SpawnProtectionTime = 3, -- seconds of damage immunity after spawning (ends early when the player fires)
	MinPlayersToStart = 1, -- players needed before the match leaves the lobby (raise for live servers)
	LobbyTime = 15, -- seconds in lobby before the match starts
	StageIntroTime = 6, -- freeze/intro time at the start of each stage
	StageTimeLimit = 8 * 60, -- seconds per stage; defenders win the stage if it expires
	StageTransitionTime = 8, -- seconds between stages
	EndScreenTime = 12, -- seconds the victory/defeat screen shows
	AttackingTeam = "Pathogen", -- invaders; the other team defends
}

return GameConfig
