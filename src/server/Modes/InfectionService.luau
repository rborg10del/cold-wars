--!strict
--[[
	InfectionService (ModuleScript, ServerScriptService.Server.Modes.InfectionService)
	Auto-loaded. The Infection game mode (weapons thread). MatchService drives it.

	Rules:
	  * Everyone starts Immune. When the round begins, "patient zero" players (about one in
	    GameConfig.Infection.ZeroRatio, at least 1) turn Pathogen.
	  * An Immune player who dies for any reason is infected: they respawn as Pathogen.
	  * Late joiners join the infection.
	  * Pathogens win when no Immune player is left; Immune win if anyone survives the timer.
	  * Solo / Studio: with a single player, Pathogen bots play the infection instead
	    (GameConfig.Infection.SoloBots), and the player must survive.

	Infected players get GameConfig.Infection.InfectedHealth max health (default 125) so a
	lone patient zero can still break a squad.

	Replicated Match attributes: ScoreImmune (survivors), ScorePathogen (infected).

	API:
		InfectionService:Run(mapData, timeLimit): string    -- yields; returns the winning team
		InfectionService:Stop()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Loader = require(Shared.Util.Loader)
local Remotes = require(Shared.Net.Remotes)

local InfectionService = { Priority = 33 }

local running = false
local connections: { RBXScriptConnection } = {}

local function config(): any
	return (GameConfig :: any).Infection
		or { ZeroRatio = 6, InfectedHealth = 125, SoloBots = 4, SoloBotTier = "Recruit" }
end

local function notifyAll(kind: string, payload: any)
	Remotes.event(Remotes.Names.Notify):FireAllClients(kind, payload)
end

local function counts(): (number, number)
	local immune, pathogen = 0, 0
	for _, player in Players:GetPlayers() do
		local team = player:GetAttribute("Team")
		if team == "Immune" then
			immune += 1
		elseif team == "Pathogen" then
			pathogen += 1
		end
	end
	return immune, pathogen
end

local function publish(match: Instance)
	local immune, pathogen = counts()
	match:SetAttribute("ScoreImmune", immune)
	match:SetAttribute("ScorePathogen", pathogen)
end

local function buffInfected(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.MaxHealth = config().InfectedHealth
		humanoid.Health = humanoid.MaxHealth
	end
end

local function infect(player: Player, match: Instance, why: string)
	local TeamService = Loader.get("TeamService")
	if player:GetAttribute("Team") == "Pathogen" then
		return
	end
	TeamService:SetTeam(player, "Pathogen")
	notifyAll("Banner", {
		Title = `{string.upper(player.DisplayName)} {why}`,
		Subtitle = "The infection spreads",
		Color = Color3.fromRGB(170, 255, 90),
		Duration = 2.5,
	})
	publish(match)
end

function InfectionService:Stop()
	running = false
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	local okBots, bots = pcall(Loader.get, "BotService")
	if okBots and bots then
		bots:DespawnAll("Pathogen")
		bots:SetGoal("Pathogen", nil)
	end
	local TeamService = Loader.get("TeamService")
	TeamService.ForcedTeam = nil
end

function InfectionService:Run(data: any, timeLimit: number): string
	local cfg = config()
	local match = ReplicatedStorage:WaitForChild("Match")
	local TeamService = Loader.get("TeamService")
	local CharacterService = Loader.get("CharacterService")
	running = true

	-- everyone starts clean
	TeamService.ForcedTeam = "Immune"
	TeamService:Rebalance()
	local players = Players:GetPlayers()
	local solo = #players <= 1

	-- patient zero(s)
	if not solo then
		local zeros = math.max(1, math.floor(#players / cfg.ZeroRatio))
		for _ = 1, zeros do
			local pool = TeamService:GetPlayers("Immune")
			if #pool <= 1 then
				break
			end
			infect(pool[math.random(1, #pool)], match, "IS PATIENT ZERO")
		end
	end
	-- late joiners are infected
	TeamService.ForcedTeam = "Pathogen"
	CharacterService:RespawnAll()
	publish(match)

	-- the infected hit harder to bring down
	local function watch(player: Player)
		table.insert(
			connections,
			player.CharacterAdded:Connect(function(character)
				if running and player:GetAttribute("Team") == "Pathogen" then
					task.defer(buffInfected, character)
				end
			end)
		)
		if player.Character and player:GetAttribute("Team") == "Pathogen" then
			task.defer(buffInfected, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(watch))
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function()
			task.defer(publish, match)
		end)
	)

	-- any Immune death = infection
	local DamageService = Loader.get("DamageService")
	table.insert(
		connections,
		DamageService.Killed:Connect(function(victim: Player?)
			if running and victim and victim:GetAttribute("Team") == "Immune" then
				infect(victim, match, "HAS BEEN INFECTED")
			end
		end)
	)

	-- solo: bots carry the infection
	local okBots, bots = pcall(Loader.get, "BotService")
	if solo and okBots and bots then
		bots:SetDefaultTier("Pathogen", cfg.SoloBotTier)
		for _ = 1, cfg.SoloBots do
			bots:Spawn("Pathogen", nil, nil, true)
		end
		local survivor = players[1]
		task.spawn(function()
			while running do
				local root = survivor and survivor.Character and survivor.Character:FindFirstChild("HumanoidRootPart")
				bots:SetGoal("Pathogen", if root and root:IsA("BasePart") then root.Position else nil)
				task.wait(2)
			end
		end)
	end

	local deadline = os.clock() + timeLimit
	local winner = "Immune"
	while running and os.clock() < deadline do
		task.wait(0.5)
		local immune, pathogen = counts()
		if #Players:GetPlayers() == 0 then
			winner = "Draw"
			break
		end
		if immune == 0 and pathogen > 0 then
			winner = "Pathogen"
			break
		end
	end
	self:Stop()
	return winner
end

return InfectionService
