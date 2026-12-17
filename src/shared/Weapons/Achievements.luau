--!strict
--[[
	Achievements (ModuleScript, ReplicatedStorage.Shared.Weapons.Achievements)
	Permanent achievements (weapons thread). Daily challenges are the foundation's
	(Shared/Config/ChallengeConfig + ProfileService:Progress); this file only adds
	lifetime goals. Server: Combat/AchievementService; UI: CAREER view in the class menu.

	A goal reads a "counter":
	  * profile stats (ProfileService): Kills, Assists, Wins, Matches, ObjectivesCaptured
	  * combat counters (AchievementService, profile field Counters): Headshots,
	    DamageDealt, UltimatesUsed, InfectionSurvivals, Kills_<AR|SMG|Shotgun|Sniper|LMG|
	    Pistol|Explosive|Grenade>
	Rewards are XP only.
]]

export type Achievement = {
	Id: string,
	Name: string,
	Description: string,
	Counter: string,
	Target: number,
	Xp: number,
}

local Achievements = {}

Achievements.List = {
	{
		Id = "FirstBlood",
		Name = "First Response",
		Description = "Get your first elimination",
		Counter = "Kills",
		Target = 1,
		Xp = 50,
	},
	{
		Id = "Kills100",
		Name = "Antibody Army",
		Description = "100 eliminations",
		Counter = "Kills",
		Target = 100,
		Xp = 300,
	},
	{
		Id = "Kills1000",
		Name = "Pandemic",
		Description = "1,000 eliminations",
		Counter = "Kills",
		Target = 1000,
		Xp = 1500,
	},
	{
		Id = "Heads50",
		Name = "Precision Strike",
		Description = "50 headshot eliminations",
		Counter = "Headshots",
		Target = 50,
		Xp = 300,
	},
	{
		Id = "Heads500",
		Name = "Neural Targeting",
		Description = "500 headshot eliminations",
		Counter = "Headshots",
		Target = 500,
		Xp = 1200,
	},
	{
		Id = "Assists50",
		Name = "Immune Synergy",
		Description = "50 assists",
		Counter = "Assists",
		Target = 50,
		Xp = 250,
	},
	{
		Id = "Damage100k",
		Name = "Sustained Response",
		Description = "Deal 100,000 damage",
		Counter = "DamageDealt",
		Target = 100000,
		Xp = 800,
	},
	{
		Id = "Ults10",
		Name = "Storm Caller",
		Description = "Use 10 ultimates",
		Counter = "UltimatesUsed",
		Target = 10,
		Xp = 250,
	},
	{ Id = "Wins10", Name = "Homeostasis", Description = "Win 10 matches", Counter = "Wins", Target = 10, Xp = 400 },
	{
		Id = "Matches50",
		Name = "Chronic Condition",
		Description = "Play 50 matches",
		Counter = "Matches",
		Target = 50,
		Xp = 500,
	},
	{
		Id = "Objectives25",
		Name = "Tissue Breach",
		Description = "Capture or destroy 25 objectives",
		Counter = "ObjectivesCaptured",
		Target = 25,
		Xp = 400,
	},
	{
		Id = "Survivor5",
		Name = "Herd Immunity",
		Description = "Survive 5 Infection matches as Immune",
		Counter = "InfectionSurvivals",
		Target = 5,
		Xp = 400,
	},
	{
		Id = "Sniper100",
		Name = "Long-Range Antigen",
		Description = "100 sniper eliminations",
		Counter = "Kills_Sniper",
		Target = 100,
		Xp = 400,
	},
	{
		Id = "Shotgun100",
		Name = "Phagocytosis",
		Description = "100 shotgun eliminations",
		Counter = "Kills_Shotgun",
		Target = 100,
		Xp = 400,
	},
	{
		Id = "Explosive100",
		Name = "Cascade Failure",
		Description = "100 launcher or cannon eliminations",
		Counter = "Kills_Explosive",
		Target = 100,
		Xp = 400,
	},
	{
		Id = "SMG100",
		Name = "Cytokine Rush",
		Description = "100 SMG eliminations",
		Counter = "Kills_SMG",
		Target = 100,
		Xp = 400,
	},
	{
		Id = "Grenade25",
		Name = "Vitamin Overdose",
		Description = "25 grenade eliminations",
		Counter = "Kills_Grenade",
		Target = 25,
		Xp = 300,
	},
	{
		Id = "Melee25",
		Name = "Close Contact",
		Description = "25 quick-melee eliminations",
		Counter = "Kills_Melee",
		Target = 25,
		Xp = 400,
	},
} :: { Achievement }

-- Weapon category -> kill counter suffix (launchers and cannons share one).
Achievements.CategoryCounter = {
	AR = "AR",
	SMG = "SMG",
	Shotgun = "Shotgun",
	Sniper = "Sniper",
	LMG = "LMG",
	Pistol = "Pistol",
	Launcher = "Explosive",
	Cannon = "Explosive",
	Grenade = "Grenade",
} :: { [string]: string }

-- Profile stats owned by ProfileService (read directly, not stored in Counters).
Achievements.ProfileStats = { Kills = true, Assists = true, Wins = true, Matches = true, ObjectivesCaptured = true }

return Achievements
