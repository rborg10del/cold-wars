--!strict
--[[
	TeamService (ModuleScript, ServerScriptService.Server.Services.TeamService)

	Owns faction membership.
	- Creates the two Roblox Team objects (Teams service) from TeamConfig.
	- Auto-assigns joining players to the smaller team.
	- Handles RequestTeam (RemoteFunction) for manual switching. With TeamConfig.FillWithBots
	  (15 v 15, bots fill the rest) a player may pick either side while it has fewer than
	  TeamSize real players; otherwise MaxImbalance applies. MatchService sets AllowTeamSwitch
	  (lobby, and mid-match in bot-fill modes with MidMatchSwitchCooldown).
	  Replicates ReplicatedStorage.Match attribute "TeamSwitch" so the client menu knows.
	- Writes player:SetAttribute("Team", "Immune" | "Pathogen") and player.Team.

	API:
		TeamService:GetTeam(player): Faction?
		TeamService:GetPlayers(team): {Player}
		TeamService:SetTeam(player, team)  -- server-forced, ignores balance
		TeamService:Rebalance()            -- FillWithBots: only trims sides above TeamSize; else counts differ by ≤ 1
		TeamService:SetAllowTeamSwitch(allow, midMatch?)
		TeamService:RequestTeam(player, team) -> boolean  -- same rules as the RequestTeam remote (15 cap, cooldown)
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
	MidMatch = false, -- switching now respawns the player; cooldown applies
}

local lastSwitch: { [Player]: number } = {}

function TeamService:SetAllowTeamSwitch(allow: boolean, midMatch: boolean?)
	self.AllowTeamSwitch = allow
	self.MidMatch = midMatch == true
	local match = ReplicatedStorage:FindFirstChild("Match")
	if match then
		match:SetAttribute("TeamSwitch", allow and self.ForcedTeam == nil)
	end
end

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
	if TeamConfig.FillWithBots then
		-- Respect choices; only trim a side that has more real players than seats.
		for _, id in TeamConfig.Order do
			local list = self:GetPlayers(id)
			while #list > TeamConfig.TeamSize do
				self:SetTeam(list[#list], TeamConfig.opposite(id))
				table.remove(list)
			end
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
	if not TeamService.AllowTeamSwitch or TeamService.ForcedTeam then
		return false
	end
	local current = TeamService:GetTeam(player)
	if current == target then
		return true
	end
	if TeamService.MidMatch and os.clock() - (lastSwitch[player] or -math.huge) < TeamConfig.MidMatchSwitchCooldown then
		return false
	end
	if TeamConfig.FillWithBots then
		return #TeamService:GetPlayers(target) < TeamConfig.TeamSize
	end
	local targetCount = #TeamService:GetPlayers(target) + 1
	local otherCount = #TeamService:GetPlayers(TeamConfig.opposite(target)) - (if current then 1 else 0)
	return targetCount - otherCount <= TeamConfig.MaxImbalance
end

-- Server-side pick (e.g. lobby deploy pads): same 15-seat cap, switch window and cooldown
-- as the RequestTeam remote. Returns true if the player is now on that team.
function TeamService:RequestTeam(player: Player, team: any): boolean
	if not TeamConfig.isFaction(team) or not canSwitch(player, team) then
		return false
	end
	if self:GetTeam(player) ~= team then
		lastSwitch[player] = os.clock()
	end
	self:SetTeam(player, team)
	return true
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
		local ok = self:RequestTeam(player, requested)
		return ok, self:GetTeam(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
		lastSwitch[player] = nil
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
