--!strict
--[[
	MatchService (ModuleScript, ServerScriptService.Server.Services.MatchService)

	The multi-stage invasion state machine:

	  Lobby ──(enough players, countdown)──► StageIntro ──► Stage ──┬─(attackers complete all objectives)─► StageTransition ─► next StageIntro
	    ▲                                                            │                                     (after last stage) ─► End (attackers win)
	    └───────────────────────── End ◄────(stage timer expires: defenders win)───────────────┘

	- Lobby: Proving Grounds, free practice, team switching allowed.
	- StageIntro: stage map loaded, everyone respawned at their team spawns,
	  objectives not active yet (short countdown).
	- Stage: objectives run (ObjectiveService); timer counts down; capturing an
	  objective adds time and moves spawns forward.
	- End: winner announced; the final-defeat cinematic hooks in here
	  (MatchEnded signal / Notify "MatchEnd"); then back to Lobby.

	Replicated state (attributes on ReplicatedStorage.Match, read by the HUD):
		Phase ("Lobby"|"StageIntro"|"Stage"|"StageTransition"|"End"),
		StageIndex, StageCount, StageId, StageTitle, StageSubtitle,
		PhaseEndsAt (workspace:GetServerTimeNow() timestamp; 0 = no timer),
		Attackers, Defenders, Winner, KillsImmune, KillsPathogen, WaitingForPlayers,
		Mode ("Invasion"|"Domination"|"Elimination"|""), ScoreImmune, ScorePathogen, ScoreTarget

	Modes rotate per match (GameConfig.ModeRotation). Domination/Elimination run on
	one random stage map using its ArenaSpawns (+ ControlPoints for Domination).

	Events to clients: Notify remote with ("StageStart", {...}), ("ObjectiveCaptured", {...}),
	("StageWon", {...}), ("MatchEnd", {Winner=..., Reason=...}).

	API:
		MatchService:GetPhase(): string
		MatchService.PhaseChanged: Signal(phase)
		MatchService.MatchEnded: Signal(winner ("Immune"|"Pathogen"|"Draw"), reason, mode)
		MatchService.StageWon: Signal(index, stage)   -- attackers completed a stage
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local TeamConfig = require(Shared.Config.TeamConfig)
local Loader = require(Shared.Util.Loader)
local Remotes = require(Shared.Net.Remotes)
local Signal = require(Shared.Util.Signal)

local MapsFolder = script.Parent.Parent:WaitForChild("Maps")

local MatchService = {
	Priority = 40,
	PhaseChanged = Signal.new(),
	MatchEnded = Signal.new(),
	StageWon = Signal.new(),
}

local match: Folder
local phase = "Lobby"
local stages: { any } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function setPhase(newPhase: string, duration: number?)
	phase = newPhase
	match:SetAttribute("Phase", newPhase)
	match:SetAttribute("PhaseEndsAt", if duration then now() + duration else 0)
	MatchService.PhaseChanged:Fire(newPhase)
end

local function notifyAll(kind: string, payload: any)
	Remotes.event(Remotes.Names.Notify):FireAllClients(kind, payload)
end

local function waitUntilPhaseEnds(checkAbort: (() -> boolean)?)
	while true do
		local endsAt = match:GetAttribute("PhaseEndsAt") :: number
		if endsAt > 0 and now() >= endsAt then
			return
		end
		if checkAbort and checkAbort() then
			return
		end
		task.wait(0.25)
	end
end

function MatchService:GetPhase(): string
	return phase
end

local function playableStages(arena: boolean?): { any }
	local list = {}
	local function addFrom(source: { any })
		for _, stage in source do
			if MapsFolder:FindFirstChild(stage.Map) then
				table.insert(list, stage)
			else
				warn(`[MatchService] stage '{stage.Id}' skipped: map module '{stage.Map}' not found`)
			end
		end
	end
	addFrom(GameConfig.Stages)
	if arena then
		addFrom(GameConfig.ArenaStages)
	end
	return list
end

local modeIndex = 0

-- Map vote (lobby, for modes that play one random stage map). Votes are stage Ids.
local votes: { [Player]: string } = {}

local function recountVotes()
	local options = string.split((match:GetAttribute("VoteOptions") or "") :: string, ",")
	local counts: { [string]: number } = {}
	for _, id in options do
		if id ~= "" then
			counts[id] = 0
		end
	end
	for player, id in votes do
		if player.Parent == Players and counts[id] then
			counts[id] += 1
		end
	end
	for id, count in counts do
		match:SetAttribute(`Votes_{id}`, count)
	end
end

local function openVote(nextMode: string)
	table.clear(votes)
	for _, list in { GameConfig.Stages, GameConfig.ArenaStages } do
		for _, stage in list do
			match:SetAttribute(`Votes_{stage.Id}`, nil)
		end
	end
	if nextMode == "Invasion" then
		match:SetAttribute("VoteOptions", "")
		return
	end
	local ids = {}
	for _, stage in playableStages(true) do
		table.insert(ids, stage.Id)
	end
	match:SetAttribute("VoteOptions", table.concat(ids, ","))
	recountVotes()
end

local function onVote(player: Player, stageId: any)
	if match:GetAttribute("Phase") ~= "Lobby" or type(stageId) ~= "string" then
		return
	end
	local options = string.split((match:GetAttribute("VoteOptions") or "") :: string, ",")
	if table.find(options, stageId) then
		votes[player] = stageId
		recountVotes()
	end
end

-- Same rules as the HUD vote buttons (LobbyVoteService pads call this).
function MatchService:CastVote(player: Player, stageId: string)
	onVote(player, stageId)
end

-- Picks the most-voted stage from `pool` (ties and no votes: random among the leaders).
local function pickVotedStage(pool: { any }): any
	local best, leaders = -1, {}
	for _, stage in pool do
		local count = (match:GetAttribute(`Votes_{stage.Id}`) or 0) :: number
		if count > best then
			best, leaders = count, { stage }
		elseif count == best then
			table.insert(leaders, stage)
		end
	end
	match:SetAttribute("VoteOptions", "")
	table.clear(votes)
	return leaders[math.random(1, #leaders)]
end

-- Debug/admin: end the current timed phase now (no effect on untimed phases).
function MatchService:SkipPhase()
	local endsAt = (match:GetAttribute("PhaseEndsAt") or 0) :: number
	if endsAt > 0 then
		match:SetAttribute("PhaseEndsAt", now())
	end
end

-- Debug/admin: make `mode` the next match's mode (must be in GameConfig.ModeRotation).
function MatchService:SetNextMode(mode: string): boolean
	local index = table.find(GameConfig.ModeRotation, mode)
	if not index then
		return false
	end
	modeIndex = index - 1
	if phase == "Lobby" then
		match:SetAttribute("NextMode", mode)
		openVote(mode)
	end
	return true
end

local function resetScores()
	match:SetAttribute("KillsImmune", 0)
	match:SetAttribute("KillsPathogen", 0)
end

local function runLobby()
	local MapService = Loader.get("MapService")
	local TeamService = Loader.get("TeamService")
	local CharacterService = Loader.get("CharacterService")

	TeamService:SetAllowTeamSwitch(true, false)
	MapService:EnterLobby()
	-- Everyone goes back to the lobby; they choose when to join the next fight (DeployService).
	for _, player in Players:GetPlayers() do
		player:SetAttribute("Deployed", false)
	end
	match:SetAttribute("StageIndex", 0)
	match:SetAttribute("StageId", "Lobby")
	match:SetAttribute("StageTitle", "PROVING GROUNDS")
	match:SetAttribute("StageSubtitle", "Warm up — match starting soon")
	match:SetAttribute("Winner", "")
	local nextMode = GameConfig.ModeRotation[modeIndex % #GameConfig.ModeRotation + 1]
	match:SetAttribute("NextMode", nextMode)
	openVote(nextMode)
	setPhase("Lobby")
	CharacterService:RespawnAll()

	-- Wait for players, then count down (restart the countdown if players drop below the minimum).
	while true do
		if #Players:GetPlayers() < GameConfig.MinPlayersToStart then
			match:SetAttribute("WaitingForPlayers", true)
			match:SetAttribute("PhaseEndsAt", 0)
			task.wait(1)
		else
			match:SetAttribute("WaitingForPlayers", false)
			setPhase("Lobby", GameConfig.LobbyTime)
			local dropped = false
			waitUntilPhaseEnds(function()
				dropped = #Players:GetPlayers() < GameConfig.MinPlayersToStart
				return dropped
			end)
			if not dropped then
				return
			end
		end
	end
end

-- Runs one stage. Returns true if the attackers completed it.
local function runStage(index: number, stage: any): boolean
	local MapService = Loader.get("MapService")
	local CharacterService = Loader.get("CharacterService")
	local ObjectiveService = Loader.get("ObjectiveService")

	local data = MapService:Load(stage.Map)
	match:SetAttribute("StageIndex", index)
	match:SetAttribute("StageCount", #stages)
	match:SetAttribute("StageId", stage.Id)
	match:SetAttribute("StageTitle", stage.Title)
	match:SetAttribute("StageSubtitle", stage.Subtitle)

	setPhase("StageIntro", GameConfig.StageIntroTime)
	CharacterService:RespawnAll()
	notifyAll("StageStart", { Index = index, Count = #stages, Title = stage.Title, Subtitle = stage.Subtitle })
	waitUntilPhaseEnds()

	local attackers = GameConfig.AttackingTeam
	local won = false
	local finished = false

	local completedConn = ObjectiveService.ObjectiveCompleted:Connect(function(objectiveIndex: number, def: any)
		notifyAll("ObjectiveCaptured", { Index = objectiveIndex, Name = def.Name, Kind = def.Kind })
		if def.SpawnsAfter then
			for team, spawns in def.SpawnsAfter do
				MapService:SetSpawns(team, spawns)
			end
		end
		-- Reward the push with extra time.
		local endsAt = match:GetAttribute("PhaseEndsAt") :: number
		match:SetAttribute("PhaseEndsAt", endsAt + GameConfig.CaptureBonusTime)
	end)
	local allConn = ObjectiveService.AllCompleted:Connect(function()
		won = true
		finished = true
	end)

	ObjectiveService:Begin(data.Objectives or {}, attackers)
	setPhase("Stage", GameConfig.StageTimeLimit)
	waitUntilPhaseEnds(function()
		return finished or #Players:GetPlayers() == 0
	end)

	completedConn:Disconnect()
	allConn:Disconnect()
	ObjectiveService:Stop()
	return won
end

local function runInvasion(): (string, string, boolean)
	stages = playableStages()
	local attackers = GameConfig.AttackingTeam
	local defenders = TeamConfig.opposite(attackers :: any)
	match:SetAttribute("Attackers", attackers)
	match:SetAttribute("Defenders", defenders)

	local winner = defenders
	local reason = "The immune system held the line"
	local cinematic = false
	for index, stage in stages do
		local won = runStage(index, stage)
		if not won then
			break
		end
		MatchService.StageWon:Fire(index, stage)
		if index == #stages then
			winner = attackers
			reason = "The host has fallen"
			cinematic = true
		else
			local nextStage = stages[index + 1]
			notifyAll("StageWon", {
				Index = index,
				Title = stage.Title,
				NextTitle = nextStage.Title,
				NextSubtitle = nextStage.Subtitle,
				NextMap = nextStage.Map,
			})
			setPhase("StageTransition", GameConfig.StageTransitionTime)
			waitUntilPhaseEnds()
		end
	end
	return winner, reason, cinematic
end

-- Domination / Elimination on one randomly chosen stage map, symmetric spawns.
local function runArena(mode: string): (string, string, boolean)
	local MapService = Loader.get("MapService")
	local CharacterService = Loader.get("CharacterService")
	local DominationService = Loader.get("DominationService")

	local stage = pickVotedStage(playableStages(true))
	local data = MapService:Load(stage.Map)
	if data.ArenaSpawns then
		for team, spawns in data.ArenaSpawns do
			MapService:SetSpawns(team, spawns)
		end
	end
	local config = (GameConfig :: any)[mode]
	local mapTitle = string.match(stage.Title, "— (.+)$") or stage.Title
	match:SetAttribute("StageIndex", 1)
	match:SetAttribute("StageCount", 1)
	match:SetAttribute("StageId", stage.Id)
	match:SetAttribute("StageTitle", `{string.upper(mode)} — {mapTitle}`)
	match:SetAttribute(
		"StageSubtitle",
		if mode == "Domination"
			then `Hold control points — first to {config.ScoreTarget}`
			else `First team to {config.KillTarget} eliminations`
	)
	match:SetAttribute("ScoreImmune", 0)
	match:SetAttribute("ScorePathogen", 0)
	match:SetAttribute("ScoreTarget", if mode == "Domination" then config.ScoreTarget else config.KillTarget)

	setPhase("StageIntro", GameConfig.StageIntroTime)
	CharacterService:RespawnAll()
	notifyAll("StageStart", {
		Index = 1,
		Count = 1,
		Title = match:GetAttribute("StageTitle"),
		Subtitle = match:GetAttribute("StageSubtitle"),
	})
	waitUntilPhaseEnds()

	if mode == "Domination" then
		DominationService:Begin(data.ControlPoints or {})
	end
	local scoreKey = if mode == "Domination" then "Score" else "Kills"
	local target = if mode == "Domination" then config.ScoreTarget else config.KillTarget
	setPhase("Stage", config.TimeLimit)
	waitUntilPhaseEnds(function()
		return (match:GetAttribute(`{scoreKey}Immune`) :: number) >= target
			or (match:GetAttribute(`{scoreKey}Pathogen`) :: number) >= target
			or #Players:GetPlayers() == 0
	end)
	DominationService:Stop()

	local immune = match:GetAttribute(`{scoreKey}Immune`) :: number
	local pathogen = match:GetAttribute(`{scoreKey}Pathogen`) :: number
	if immune == pathogen then
		return "Draw", "Dead even — nobody controls the host", false
	end
	local winner = if immune > pathogen then "Immune" else "Pathogen"
	local reason = if winner == "Immune" then "The immune response wins out" else "The infection takes hold"
	return winner, reason, false
end

-- Survival: all players defend the host against bot waves on a random stage map.
local function runSurvival(): (string, string, boolean)
	local MapService = Loader.get("MapService")
	local CharacterService = Loader.get("CharacterService")
	local SurvivalService = Loader.get("SurvivalService")

	local stage = pickVotedStage(playableStages(true))
	local data = MapService:Load(stage.Map)
	local mapTitle = string.match(stage.Title, "— (.+)$") or stage.Title
	match:SetAttribute("Attackers", "Pathogen")
	match:SetAttribute("Defenders", "Immune")
	match:SetAttribute("StageIndex", 1)
	match:SetAttribute("StageCount", 1)
	match:SetAttribute("StageId", stage.Id)
	match:SetAttribute("StageTitle", `SURVIVAL — {mapTitle}`)
	match:SetAttribute("StageSubtitle", "Hold the host's core against the infection waves")

	setPhase("StageIntro", GameConfig.StageIntroTime)
	CharacterService:RespawnAll()
	notifyAll("StageStart", {
		Index = 1,
		Count = 1,
		Title = match:GetAttribute("StageTitle"),
		Subtitle = match:GetAttribute("StageSubtitle"),
	})
	waitUntilPhaseEnds()

	setPhase("Stage") -- no global timer; waves have their own limits
	local won = SurvivalService:Run(data)
	SurvivalService:Stop()
	if won then
		return "Immune", "The host fought off the infection", false
	end
	return "Pathogen", "The host has fallen", true
end

-- Infection (weapons thread, Modes/InfectionService): everyone starts Immune, the dead turn.
local function runInfection(): (string, string, boolean)
	local MapService = Loader.get("MapService")
	local InfectionService = Loader.get("InfectionService")
	local config = (GameConfig :: any).Infection

	local stage = pickVotedStage(playableStages(true))
	local data = MapService:Load(stage.Map)
	if data.ArenaSpawns then
		for team, spawns in data.ArenaSpawns do
			MapService:SetSpawns(team, spawns)
		end
	end
	local mapTitle = string.match(stage.Title, "— (.+)$") or stage.Title
	match:SetAttribute("StageIndex", 1)
	match:SetAttribute("StageCount", 1)
	match:SetAttribute("StageId", stage.Id)
	match:SetAttribute("StageTitle", `INFECTION — {mapTitle}`)
	match:SetAttribute("StageSubtitle", "Survive the outbreak. The fallen join the infection.")

	setPhase("StageIntro", GameConfig.StageIntroTime)
	Loader.get("CharacterService"):RespawnAll()
	notifyAll("StageStart", {
		Index = 1,
		Count = 1,
		Title = match:GetAttribute("StageTitle"),
		Subtitle = match:GetAttribute("StageSubtitle"),
	})
	waitUntilPhaseEnds()

	setPhase("Stage", config.TimeLimit)
	local winner = InfectionService:Run(data, config.TimeLimit)
	if winner == "Pathogen" then
		return "Pathogen", "Total infection: no healthy cells left", false
	elseif winner == "Draw" then
		return "Draw", "Nobody left to infect", false
	end
	return "Immune", "The survivors held out", false
end

local function runMatch()
	local TeamService = Loader.get("TeamService")
	modeIndex = modeIndex % #GameConfig.ModeRotation + 1
	local mode = GameConfig.ModeRotation[modeIndex]
	match:SetAttribute("Mode", mode)

	TeamService.ForcedTeam = if mode == "Survival" then "Immune" else nil
	-- 15 v 15 with bot fill: sides stay open mid-match (cooldown in TeamService).
	TeamService:SetAllowTeamSwitch(TeamConfig.FillWithBots and TeamConfig.BotFillModes[mode] == true, true)
	TeamService:Rebalance()
	resetScores()

	local winner, reason, cinematic
	if mode == "Survival" then
		winner, reason, cinematic = runSurvival()
	elseif mode == "Infection" then
		winner, reason, cinematic = runInfection()
	elseif mode == "Domination" or mode == "Elimination" then
		winner, reason, cinematic = runArena(mode)
	else
		winner, reason, cinematic = runInvasion()
	end

	match:SetAttribute("Winner", winner)
	TeamService:SetAllowTeamSwitch(false)
	setPhase("End", GameConfig.EndScreenTime)
	notifyAll("MatchEnd", { Winner = winner, Reason = reason, Cinematic = cinematic, Mode = mode })
	MatchService.MatchEnded:Fire(winner, reason, mode)
	waitUntilPhaseEnds()
	match:SetAttribute("Mode", "")
	TeamService.ForcedTeam = nil
end

function MatchService:Init()
	local existing = ReplicatedStorage:FindFirstChild("Match")
	if existing and existing:IsA("Folder") then
		match = existing
	else
		match = Instance.new("Folder")
		match.Name = "Match"
		match.Parent = ReplicatedStorage
	end
	match:SetAttribute("Phase", "Lobby")
	match:SetAttribute("PhaseEndsAt", 0)
	match:SetAttribute("VoteOptions", "")
	match:SetAttribute("NextMode", "")
	Remotes.event(Remotes.Names.VoteMap).OnServerEvent:Connect(onVote)
	Players.PlayerRemoving:Connect(function(player)
		if votes[player] then
			votes[player] = nil
			recountVotes()
		end
	end)
	match:SetAttribute("StageIndex", 0)
	match:SetAttribute("StageCount", #GameConfig.Stages)
	match:SetAttribute("Attackers", GameConfig.AttackingTeam)
	match:SetAttribute("Defenders", TeamConfig.opposite(GameConfig.AttackingTeam :: any))
	match:SetAttribute("Winner", "")
	match:SetAttribute("Mode", "")
	match:SetAttribute("ScoreImmune", 0)
	match:SetAttribute("ScorePathogen", 0)
	match:SetAttribute("ScoreTarget", 0)
	resetScores()
end

function MatchService:Start()
	-- No spawning during the end screen.
	Loader.get("CharacterService").SpawnGate = function(_player: Player)
		return phase ~= "End"
	end

	-- Kill tally from the combat system, if present.
	local ok, damageService = pcall(Loader.get, "DamageService")
	if ok and damageService and damageService.Killed then
		-- Team kill tally. Players and combat bots both count (15 v 15 bot fill); with no
		-- killer player the kill came from a bot, so it goes to the victim's enemies.
		local function tally(victimTeam: any, killer: Player?, selfKill: boolean)
			if selfKill or not TeamConfig.isFaction(victimTeam) then
				return
			end
			local team = if killer then killer:GetAttribute("Team") else TeamConfig.opposite(victimTeam)
			if team == victimTeam or not TeamConfig.isFaction(team) then
				return
			end
			-- Lobby practice kills don't count toward the match.
			if killer and killer:GetAttribute("Deployed") ~= true then
				return
			end
			local key = `Kills{team}`
			match:SetAttribute(key, (match:GetAttribute(key) :: number) + 1)
		end
		damageService.Killed:Connect(function(victim: Player?, killer: Player?)
			if victim == nil then
				return
			end
			tally(victim:GetAttribute("Team"), killer, killer == victim)
		end)
		if damageService.NpcKilled then
			damageService.NpcKilled:Connect(function(victimModel: Model, killer: Player?)
				-- only combat bots (not dummies or decoys)
				if victimModel:GetAttribute("IsBot") ~= true or victimModel:GetAttribute("IsDecoy") then
					return
				end
				tally(victimModel:GetAttribute("Team"), killer, false)
			end)
		end
	end

	while true do
		local ok2, err = pcall(function()
			runLobby()
			runMatch()
		end)
		if not ok2 then
			warn(`[MatchService] match loop error: {err}`)
			task.wait(3)
		end
	end
end

return MatchService
