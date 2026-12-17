--!strict
--[[
	DebugService (ModuleScript, ServerScriptService.Server.Services.DebugService)

	Test commands for Risto while play-testing: skip the current phase, pick the
	next mode, spawn/clear bots, add XP, respawn, reset daily challenges.
	Allowed only in Studio or for the place owner (game.CreatorId, user-owned
	places). Authorized players get the attribute "DebugAdmin" = true and can
	open the panel with F4 (DebugController).

	Remote: DebugCommand (command: string, arg: any)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loader = require(Shared.Util.Loader)
local Remotes = require(Shared.Net.Remotes)

local DebugService = {
	Priority = 90,
}

local function authorized(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
end

local function spawnBots(player: Player, team: string)
	local okBots, bots = pcall(Loader.get, "BotService")
	if not okBots or not bots then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for i = 1, 4 do
		local cf = if root then root.CFrame * CFrame.new((i - 2.5) * 8, 3, -40) else nil
		pcall(bots.Spawn, bots, team, cf, nil, false)
	end
end

local commands: { [string]: (Player, any) -> () } = {
	SkipPhase = function()
		Loader.get("MatchService"):SkipPhase()
	end,
	NextMode = function(_, mode)
		if type(mode) == "string" then
			Loader.get("MatchService"):SetNextMode(mode)
		end
	end,
	SpawnEnemies = function(player)
		local team = player:GetAttribute("Team")
		spawnBots(player, if team == "Pathogen" then "Immune" else "Pathogen")
	end,
	SpawnAllies = function(player)
		local team = player:GetAttribute("Team")
		spawnBots(player, if team == "Pathogen" then "Pathogen" else "Immune")
	end,
	ClearBots = function()
		local okBots, bots = pcall(Loader.get, "BotService")
		if okBots and bots then
			bots:DespawnAll()
		end
	end,
	AddXp = function(player)
		Loader.get("ProfileService"):AddXp(player, 1000, "Debug")
	end,
	Respawn = function(player)
		Loader.get("CharacterService"):Spawn(player)
	end,
	ProgressChallenges = function(player)
		local profiles = Loader.get("ProfileService")
		for _, key in { "Kills", "Assists", "ObjectivesCaptured", "Wins", "Matches", "StagesWon", "KillsImmune", "KillsPathogen", "SurvivalWaves" } do
			profiles:Progress(player, key, 5)
		end
	end,
	-- Weapons thread (cross-area edit noted in PROJECT_STATE)
	RefillAmmo = function(player)
		Loader.get("WeaponService"):RefillAmmo(player, 1)
	end,
	FullUltimate = function(player)
		Loader.get("UltimateService"):AddCharge(player, 100)
	end,
	ResetAbility = function(player)
		Loader.get("AbilityService"):ResetCooldowns(player)
	end,
	BotTier = function(_, tier)
		local CombatConfig = require(Shared.Weapons.CombatConfig)
		if type(tier) == "string" and CombatConfig.Bots.Tiers[tier] then
			local bots = Loader.get("BotService")
			bots:SetDefaultTier("Immune", tier)
			bots:SetDefaultTier("Pathogen", tier)
		end
	end,
	SpawnDummyEnemy = function(player)
		-- one enemy bot that stands 12 studs ahead: quick hit-reaction / melee checks
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local team = player:GetAttribute("Team")
		if root then
			Loader.get("BotService"):Spawn(
				if team == "Pathogen" then "Immune" else "Pathogen",
				root.CFrame * CFrame.new(0, 3, -12),
				nil,
				false
			)
		end
	end,
}

function DebugService:Init()
	Remotes.event(Remotes.Names.DebugCommand).OnServerEvent:Connect(function(player: Player, command: any, arg: any)
		if type(command) ~= "string" or not authorized(player) then
			return
		end
		local handler = commands[command]
		if handler then
			local ok, err = pcall(function()
				handler(player, arg)
			end)
			if not ok then
				warn(`[DebugService] {command} failed: {err}`)
			end
		end
	end)
	local function mark(player: Player)
		if authorized(player) then
			player:SetAttribute("DebugAdmin", true)
		end
	end
	Players.PlayerAdded:Connect(mark)
	for _, player in Players:GetPlayers() do
		mark(player)
	end
end

return DebugService
