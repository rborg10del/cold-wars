--!strict
--[[
	TeamConfig (ModuleScript, ReplicatedStorage.Shared.Config.TeamConfig)
	Faction identity: names, colors, auto-balance rules.
	The player's faction is stored as the replicated attribute player:GetAttribute("Team").
]]

export type Faction = "Immune" | "Pathogen"

export type TeamDef = {
	Id: Faction,
	DisplayName: string,
	ShortName: string,
	TeamColor: BrickColor, -- Roblox Teams service color (must differ between teams)
	Primary: Color3, -- body color
	Secondary: Color3, -- details (nucleus, spikes)
	Accent: Color3, -- glow / UI accent
	Material: Enum.Material,
}

local TeamConfig = {}

TeamConfig.Order = { "Immune" :: Faction, "Pathogen" :: Faction }

TeamConfig.Teams = {
	Immune = {
		Id = "Immune",
		DisplayName = "Immune System",
		ShortName = "IMMUNE",
		TeamColor = BrickColor.new("Institutional white"),
		Primary = Color3.fromRGB(232, 238, 255),
		Secondary = Color3.fromRGB(122, 86, 214),
		Accent = Color3.fromRGB(70, 180, 255),
		Material = Enum.Material.SmoothPlastic,
	},
	Pathogen = {
		Id = "Pathogen",
		DisplayName = "Pathogens",
		ShortName = "PATHOGEN",
		TeamColor = BrickColor.new("Lime green"),
		Primary = Color3.fromRGB(118, 214, 64),
		Secondary = Color3.fromRGB(214, 48, 140),
		Accent = Color3.fromRGB(255, 70, 160),
		Material = Enum.Material.SmoothPlastic,
	},
} :: { [string]: TeamDef }

-- Team size (D28: 15 v 15). Slots not taken by real players are filled with bots
-- (BotFillService) in Invasion / Domination / Elimination. Set the place's Max Players
-- to 2 * TeamSize (30) in Studio: Game Settings > Places.
TeamConfig.TeamSize = 15
TeamConfig.FillWithBots = true
-- Modes that are topped up to TeamSize with bots (Survival and Infection run their own bots).
TeamConfig.BotFillModes = { Invasion = true, Domination = true, Elimination = true } :: { [string]: boolean }
-- Bots added per spawn tick and seconds between ticks (spreads the cost of building 28 rigs).
TeamConfig.BotFillPerTick = 3
TeamConfig.BotFillTickInterval = 0.5
-- Hard cap on fill bots across both teams (server performance safety valve).
TeamConfig.MaxFillBots = 28
-- Seconds a fill bot stays down before its slot respawns it.
TeamConfig.BotFillRespawnTime = 6
-- Bot difficulty for fill bots ("Recruit" | "Regular" | "Veteran" | "Elite").
TeamConfig.BotFillTier = "Regular"

-- Largest allowed difference in player count when a player picks a team.
-- Only used when FillWithBots is false; with bots, players may pick either side
-- as long as that side has fewer than TeamSize real players.
TeamConfig.MaxImbalance = 1
-- Mid-match side switches (respawns you on the new side): minimum seconds between them.
TeamConfig.MidMatchSwitchCooldown = 20

function TeamConfig.isFaction(value: any): boolean
	return value == "Immune" or value == "Pathogen"
end

function TeamConfig.opposite(team: Faction): Faction
	return if team == "Immune" then "Pathogen" :: Faction else "Immune" :: Faction
end

return TeamConfig
