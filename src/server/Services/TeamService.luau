--!strict
--[[
	TeamService (ModuleScript, ServerScriptService.Server.Services.TeamService)

	Owns faction membership.
	- Creates the two Roblox Team objects (Teams service) from TeamConfig.
	- Auto-assigns joining players to the smaller team.
	- Handles RequestTeam (RemoteFunction) for manual switching, respecting MaxImbalance
	  and whether the match allows switching (MatchService sets AllowTeamSwitch).
	- Writes player:SetAttribute("Team", "Immune" | "Pathogen") and player.Team.

	API:
		TeamService:GetTeam(player): Faction?
		TeamService:GetPlayers(team): {Player}
		TeamService:SetTeam(player, team)  -- server-forced, ignores balance
		TeamService:Rebalance()            -- moves players until counts differ by ≤ 1
		TeamService.TeamChanged: Signal(player, newTeam, oldTeam?)
		TeamService.AllowTeamSwitch: boolean
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")

local Shared = ReplicatedStorage.Shared
local TeamConfig = require(Shared.Config.TeamConfig)
local Remotes = require(Shared.Net.Remotes)
local Signal = require(Shared.Util.Signal)

type Faction = TeamConfig.Faction

local TeamService = {
	Priority = 10,
	TeamChanged = Signal.new(),
	AllowTeamSwitch = true,
	ForcedTeam = nil :: string?, -- when set (e.g. Survival), every player is put on this team
}

local teamObjects: { [string]: Team } = {}

function TeamService:GetTeam(player: Player): Faction?
	local team = player:GetAttribute("Team")
	if TeamConfig.isFaction(team) then
		return team :: Faction
	end
	return nil
end

function TeamService:GetPlayers(team: Faction): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Team") == team then
			table.insert(list, player)
		end
	end
	return list
end

function TeamService:SetTeam(player: Player, team: Faction)
	local old = self:GetTeam(player)
	if old == team then
		return
	end
	player:SetAttribute("Team", team)
	player.Team = teamObjects[team]
	self.TeamChanged:Fire(player, team, old)
end

function TeamService:GetSmallerTeam(): Faction
	local immune = #self:GetPlayers("Immune")
	local pathogen = #self:GetPlayers("Pathogen")
	if immune == pathogen then
		return TeamConfig.Order[math.random(1, 2)]
	end
	return if immune < pathogen then "Immune" :: Faction else "Pathogen" :: Faction
end

function TeamService:Rebalance()
	if self.ForcedTeam then
		for _, player in Players:GetPlayers() do
			self:SetTeam(player, self.ForcedTeam :: any)
		end
		return
	end
	while true do
		local immune = self:GetPlayers("Immune")
		local pathogen = self:GetPlayers("Pathogen")
		local diff = #immune - #pathogen
		if math.abs(diff) <= TeamConfig.MaxImbalance then
			return
		end
		local from = if diff > 0 then immune else pathogen
		local to: Faction = if diff > 0 then "Pathogen" :: Faction else "Immune" :: Faction
		-- Move the most recently joined player (least disruptive).
		self:SetTeam(from[#from], to)
	end
end

local function canSwitch(player: Player, target: Faction): boolean
	if not TeamService.AllowTeamSwitch then
		return false
	end
	local current = TeamService:GetTeam(player)
	if current == target then
		return true
	end
	local targetCount = #TeamService:GetPlayers(target) + 1
	local otherCount = #TeamService:GetPlayers(TeamConfig.opposite(target)) - (if current then 1 else 0)
	return targetCount - otherCount <= TeamConfig.MaxImbalance
end

function TeamService:Init()
	for _, id in TeamConfig.Order do
		local def = TeamConfig.Teams[id]
		local team = Instance.new("Team")
		team.Name = def.DisplayName
		team.TeamColor = def.TeamColor
		team.AutoAssignable = false
		team:SetAttribute("Faction", id)
		team.Parent = Teams
		teamObjects[id] = team
	end

	local requestTeam = Remotes.func(Remotes.Names.RequestTeam)
	local lastRequest: { [Player]: number } = {}
	requestTeam.OnServerInvoke = function(player: Player, requested: any)
		local now = os.clock()
		if (lastRequest[player] or 0) + 1 > now then
			return false, self:GetTeam(player)
		end
		lastRequest[player] = now
		if not TeamConfig.isFaction(requested) then
			return false, self:GetTeam(player)
		end
		if not canSwitch(player, requested) then
			return false, self:GetTeam(player)
		end
		self:SetTeam(player, requested)
		return true, requested
	end

	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

function TeamService:Start()
	local function onPlayer(player: Player)
		local forced = self.ForcedTeam
		self:SetTeam(player, if forced and TeamConfig.isFaction(forced) then forced :: any else self:GetSmallerTeam())
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
end

return TeamService
