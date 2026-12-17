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

-- Largest allowed difference in player count when a player picks a team.
TeamConfig.MaxImbalance = 1

function TeamConfig.isFaction(value: any): boolean
	return value == "Immune" or value == "Pathogen"
end

function TeamConfig.opposite(team: Faction): Faction
	return if team == "Immune" then "Pathogen" :: Faction else "Immune" :: Faction
end

return TeamConfig
