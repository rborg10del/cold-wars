--!strict
--[[
	GameConfig (ModuleScript, ReplicatedStorage.Shared.Config.GameConfig)
	Match-level tunables: respawn, spawn protection, round timings.
]]

local RunService = game:GetService("RunService")

local GameConfig = {
	RespawnTime = 4, -- seconds between death and respawn
	SpawnProtectionTime = 3, -- seconds of damage immunity after spawning (ends early when the player fires)
	MinPlayersToStart = 1, -- players needed before the match leaves the lobby (raise for live servers)
	LobbyTime = 45, -- seconds in lobby before the match starts (time to look around and vote)
	StageIntroTime = 6, -- freeze/intro time at the start of each stage
	StageTimeLimit = 8 * 60, -- seconds per stage; defenders win the stage if it expires
	StageTransitionTime = 8, -- seconds between stages
	EndScreenTime = 18, -- seconds the end screen shows (includes the ~9 s host-defeat cinematic)
	AttackingTeam = "Pathogen", -- invaders; the other team defends
	LobbyMap = "VesselHub", -- the training course inside an artery; "ProvingGrounds" is the plain version
	LobbyOffset = Vector3.new(0, 0, 9000), -- the persistent lobby sits here, far from the stage maps

	-- The invasion: stages in order (D19: outside the nose → inside the nostril → the lungs).
	-- `Map` is a module in src/server/Maps. Stages whose map module doesn't exist yet are skipped.
	Stages = {
		{
			Id = "Nose",
			Map = "NoseStage",
			Title = "STAGE 1 — THE NOSE",
			Subtitle = "Land on the face and breach the nostril",
		},
		{
			Id = "Nostril",
			Map = "NostrilStage",
			Title = "STAGE 2 — THE NOSTRIL",
			Subtitle = "Push up the nasal cavity",
		},
		{ Id = "Lungs", Map = "LungStage", Title = "STAGE 3 — THE LUNGS", Subtitle = "Seize the oxygen exchange" },
	},
	-- Extra maps for the single-map modes (Domination, Elimination, Survival, Infection) only.
	ArenaStages = {
		{ Id = "Skin", Map = "SkinStage", Title = "THE SKIN", Subtitle = "Breach the epidermis" },
		{ Id = "Brain", Map = "BrainStage", Title = "THE BRAIN", Subtitle = "Destroy the neural core" },
	},

	-- Game modes, rotated each match. "Invasion" = the multi-stage campaign above.
	ModeRotation = { "Invasion", "Domination", "Invasion", "Elimination", "Survival", "Infection" },
	Survival = {
		Waves = 10,
		BotsFirstWave = 4,
		BotsPerWave = 2, -- added each wave
		MaxBots = 24,
		Intermission = 12, -- seconds between waves
		HostVitality = 100,
		DrainPerBotPerSecond = 2.5, -- while a bot stands in the core zone with no defender inside
		WaveTimeLimit = 4 * 60,
		-- Bot difficulty tier per wave (BotService tiers); the last entry whose FromWave is reached wins.
		TierByWave = {
			{ FromWave = 1, Tier = "Recruit" },
			{ FromWave = 3, Tier = "Regular" },
			{ FromWave = 7, Tier = "Veteran" },
		},
		FinalWaveElites = 3, -- this many bots on the last wave spawn as "Elite"
	},
	Domination = {
		ScoreTarget = 250, -- first team to this many points wins
		PointsPerSecond = 1, -- per control point owned
		CaptureTime = 10, -- seconds for one player to flip a neutral point (twice that from enemy-owned)
		TimeLimit = 10 * 60,
	},
	Elimination = {
		KillTarget = 100, -- 15 v 15 with bots (D28): bot kills count too
		TimeLimit = 10 * 60,
	},
	-- Infection (weapons thread, Modes/InfectionService): survivors vs a spreading infection.
	Infection = {
		TimeLimit = 6 * 60,
		ZeroRatio = 6, -- one patient zero per this many players (min 1)
		InfectedHealth = 125,
		SoloBots = 4, -- Studio/solo: Pathogen bots hunt the lone survivor
		SoloBotTier = "Recruit",
	},

	-- Capture zones
	CaptureTime = 30, -- seconds for one attacker to capture a point from 0 to 100%
	CaptureExtraPlayerBonus = 0.3, -- each extra attacker adds this much capture speed
	CaptureMaxMultiplier = 2.2,
	CaptureDecayRate = 0.25, -- progress lost per second (fraction of CaptureTime speed) when attackers leave
	CaptureBonusTime = 90, -- seconds added to the stage timer when an objective is captured

	-- Destructible core (final objective of a stage)
	CoreHealth = 4000,
	CoreZoneDamagePerSecond = 40, -- per attacker standing in the core zone (weapons add more)
}

-- Faster timings when testing in Roblox Studio. Set to false to test real match pacing in Studio.
-- Title screen shown once when a player joins (TitleController).
GameConfig.TitleScreen = {
	Enabled = true,
	InStudio = false, -- skip it while play-testing in Studio
	OrbitRadius = 120, -- stays inside the VesselHub artery (apex y ≈ 107)
	OrbitHeight = 40,
	OrbitSpeed = 0.06, -- radians/s
	FadeTime = 0.6,
}

-- Physical map vote in the lobby (LobbyVoteService): pads on an arc at the lobby map's VoteArea.
GameConfig.LobbyVote = {
	Radius = 30, -- arc radius (studs)
	ArcDegrees = 110, -- spread of the pads across the arc
	PadDiameter = 16,
	BeamHeight = 40,
	SignHeight = 24,
	SignWidth = 60, -- studs
	LabelDistance = 260,
	PollInterval = 0.25, -- seconds between "who is standing on a pad" checks
}

-- Spawn safety + out-of-world rescue (CharacterService:Place, RescueService, SpawnSafetyController).
GameConfig.Rescue = {
	StreamTimeout = 4, -- seconds RequestStreamAroundAsync may wait before a spawn/teleport
	KillY = -160, -- below this (or the map's KillY) a body is rescued to its team spawn
	CheckInterval = 0.5, -- seconds between server checks
	StuckChecks = 4, -- consecutive checks with the torso inside solid terrain before unsticking
	HoldMaxTime = 5, -- client: longest it holds a placed body waiting to see ground
	GroundProbe = 40, -- client: studs to look down for ground before letting go
}

-- Lobby JOIN pads (DeployService) and leaving the fight (key L).
GameConfig.Deploy = {
	PadDiameter = 14,
	Spacing = 24, -- studs between pads
	Cooldown = 2, -- seconds between deploy / return actions per player
	PollInterval = 0.25,
}

GameConfig.StudioQuickTest = true
if GameConfig.StudioQuickTest and RunService:IsStudio() then
	GameConfig.LobbyTime = 30
	GameConfig.StageIntroTime = 3
	GameConfig.StageTransitionTime = 4
	GameConfig.CaptureTime = 8
	GameConfig.CoreHealth = 800
	GameConfig.Domination.ScoreTarget = 60
	GameConfig.Elimination.KillTarget = 5
	GameConfig.Survival.Waves = 3
end

return GameConfig
