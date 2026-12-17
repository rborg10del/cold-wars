--!strict
--[[
	ChallengeConfig (ModuleScript, ReplicatedStorage.Shared.Config.ChallengeConfig)

	Daily challenges: every UTC day each player gets `DailyCount` challenges
	picked deterministically from `Pool` (same set for everyone that day).
	Progress keys are counted by ProfileService:Progress(player, key, n):
		Kills, Assists, ObjectivesCaptured, Wins, Matches, StagesWon,
		KillsImmune, KillsPathogen (kills while playing that faction),
		SurvivalWaves (waves cleared in Survival)
		Headshots, DamageDealt, UltimatesUsed, Kills_<Sniper|Shotgun|SMG|Explosive|...>
		  (weapons thread, Combat/AchievementService)
	Completing one awards its XP once. XP only, nothing that affects combat.
]]

export type Challenge = {
	Id: string,
	Key: string,
	Goal: number,
	Xp: number,
	Text: string,
}

local ChallengeConfig = {}

ChallengeConfig.DailyCount = 3

ChallengeConfig.Pool = {
	{ Id = "kills15", Key = "Kills", Goal = 15, Xp = 400, Text = "Get 15 eliminations" },
	{ Id = "kills40", Key = "Kills", Goal = 40, Xp = 900, Text = "Get 40 eliminations" },
	{ Id = "assists10", Key = "Assists", Goal = 10, Xp = 400, Text = "Get 10 assists" },
	{ Id = "obj3", Key = "ObjectivesCaptured", Goal = 3, Xp = 500, Text = "Capture or destroy 3 objectives" },
	{ Id = "win1", Key = "Wins", Goal = 1, Xp = 400, Text = "Win a match" },
	{ Id = "win3", Key = "Wins", Goal = 3, Xp = 1000, Text = "Win 3 matches" },
	{ Id = "play3", Key = "Matches", Goal = 3, Xp = 350, Text = "Finish 3 matches" },
	{ Id = "stage2", Key = "StagesWon", Goal = 2, Xp = 500, Text = "Breach 2 stages as an attacker" },
	{ Id = "immune10", Key = "KillsImmune", Goal = 10, Xp = 450, Text = "Eliminate 10 pathogens as the Immune System" },
	{ Id = "pathogen10", Key = "KillsPathogen", Goal = 10, Xp = 450, Text = "Eliminate 10 white blood cells as a Pathogen" },
	{ Id = "heads5", Key = "Headshots", Goal = 5, Xp = 450, Text = "Get 5 headshot eliminations" },
	{ Id = "damage5k", Key = "DamageDealt", Goal = 5000, Xp = 450, Text = "Deal 5,000 damage" },
	{ Id = "ult2", Key = "UltimatesUsed", Goal = 2, Xp = 400, Text = "Use 2 ultimates" },
	{ Id = "sniper5", Key = "Kills_Sniper", Goal = 5, Xp = 400, Text = "Get 5 sniper eliminations" },
	{ Id = "shotgun8", Key = "Kills_Shotgun", Goal = 8, Xp = 400, Text = "Get 8 shotgun eliminations" },
	{ Id = "waves5", Key = "SurvivalWaves", Goal = 5, Xp = 500, Text = "Clear 5 Survival waves" },
} :: { Challenge }

local byId: { [string]: Challenge } = {}
for _, challenge in ChallengeConfig.Pool do
	byId[challenge.Id] = challenge
end
ChallengeConfig.ById = byId

function ChallengeConfig.today(): number
	return os.time() // 86400
end

-- The challenge ids for a given day (deterministic; never two with the same key).
function ChallengeConfig.forDay(day: number): { string }
	local rng = Random.new(day * 7919 + 13)
	local order = table.clone(ChallengeConfig.Pool)
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	local picked: { string } = {}
	local keys: { [string]: boolean } = {}
	for _, challenge in order do
		if not keys[challenge.Key] then
			keys[challenge.Key] = true
			table.insert(picked, challenge.Id)
			if #picked >= ChallengeConfig.DailyCount then
				break
			end
		end
	end
	return picked
end

return ChallengeConfig
