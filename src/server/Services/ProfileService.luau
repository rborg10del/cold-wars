--!strict
--[[
	ProfileService (ModuleScript, ServerScriptService.Server.Services.ProfileService)

	Persistent player profiles (DataStoreService): XP, level and lifetime stats.
	- Loads on join (with retries); saves on leave, every AutosaveInterval, and on
	  server shutdown (BindToClose).
	- If DataStores are unavailable (e.g. Studio without "Enable Studio Access to
	  API Services"), profiles still work for the session but are not saved; a
	  single warning is printed.
	- Replicates player attributes: Level, XP, XPToNext (for UI).
	- Awards XP from combat (DamageService.Killed), objectives and match results,
	  and fires the Notify remote ("XP", {Amount, Reason, Level, LeveledUp}).

	Stored data (version 1):
		{ Version = 1, XP = n, Level = n, Kills = n, Deaths = n, Assists = n,
		  Wins = n, Losses = n, Matches = n, ObjectivesCaptured = n }

	API:
		ProfileService:Get(player): table?
		ProfileService:AddXp(player, amount, reason)
		ProfileService:Increment(player, statName, amount?)
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ProgressionConfig = require(Shared.Config.ProgressionConfig)
local CosmeticsConfig = require(Shared.Config.CosmeticsConfig)
local SettingsConfig = require(Shared.Config.SettingsConfig)
local ChallengeConfig = require(Shared.Config.ChallengeConfig)
local GameConfig = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local ProfileService = {
	Priority = 50,
}

type Profile = {
	Version: number,
	XP: number,
	Level: number,
	Kills: number,
	Deaths: number,
	Assists: number,
	Wins: number,
	Losses: number,
	Matches: number,
	ObjectivesCaptured: number,
	StrainImmune: string,
	StrainPathogen: string,
	WeaponSkins: { [string]: string }, -- weapons thread (ArmoryService): weaponId -> skin id
	WeaponStats: { [string]: any }, -- weapons thread (ArmoryService): weaponId -> { K, H }
	Counters: { [string]: number }, -- weapons thread (AchievementService): combat counters
	Achievements: { [string]: boolean }, -- weapons thread (AchievementService): unlocked ids
	Settings: { [string]: any }, -- SettingsConfig id -> value (sanitized)
	Challenges: { Day: number, Progress: { [string]: number }, Done: { [string]: boolean } }, -- daily (ChallengeConfig)
}

local profiles: { [Player]: Profile } = {}
local loaded: { [Player]: boolean } = {} -- true only if loaded from the store (safe to save)
local store: DataStore? = nil
local storeWarned = false

local function defaultProfile(): Profile
	return {
		Version = 1,
		XP = 0,
		Level = 1,
		Kills = 0,
		Deaths = 0,
		Assists = 0,
		Wins = 0,
		Losses = 0,
		Matches = 0,
		ObjectivesCaptured = 0,
		StrainImmune = "Default",
		StrainPathogen = "Default",
		WeaponSkins = {},
		WeaponStats = {},
		Counters = {},
		Achievements = {},
		Settings = {},
		Challenges = { Day = 0, Progress = {}, Done = {} },
	}
end

-- Resets daily challenge progress when the UTC day changes.
local function ensureChallengeDay(profile: Profile)
	local today = ChallengeConfig.today()
	local c = profile.Challenges
	if type(c) ~= "table" or c.Day ~= today or type(c.Progress) ~= "table" or type(c.Done) ~= "table" then
		profile.Challenges = { Day = today, Progress = {}, Done = {} }
	end
end

-- Replicates today's challenges as a JSON string attribute "Challenges":
-- [{ Id, Text, Goal, Progress, Done, Xp }].
local function publishChallenges(player: Player, profile: Profile)
	ensureChallengeDay(profile)
	local list = {}
	for _, id in ChallengeConfig.forDay(profile.Challenges.Day) do
		local def = ChallengeConfig.ById[id]
		table.insert(list, {
			Id = id,
			Text = def.Text,
			Goal = def.Goal,
			Xp = def.Xp,
			Progress = math.min(profile.Challenges.Progress[id] or 0, def.Goal),
			Done = profile.Challenges.Done[id] == true,
		})
	end
	player:SetAttribute("Challenges", HttpService:JSONEncode(list))
end

local function keyFor(player: Player): string
	return `player_{player.UserId}`
end

local function publish(player: Player)
	local profile = profiles[player]
	if profile then
		player:SetAttribute("Level", profile.Level)
		player:SetAttribute("XP", profile.XP)
		player:SetAttribute("XPToNext", ProgressionConfig.xpToNext(profile.Level))
		player:SetAttribute("StrainImmune", profile.StrainImmune)
		player:SetAttribute("StrainPathogen", profile.StrainPathogen)
		for _, setting in SettingsConfig.List do
			local value = SettingsConfig.sanitize(setting.Id, profile.Settings[setting.Id])
			player:SetAttribute(`Setting_{setting.Id}`, if value ~= nil then value else setting.Default)
		end
		player:SetAttribute("SettingsLoaded", true)
		publishChallenges(player, profile)
	end
end

local lastSettingsSave: { [Player]: number } = {}

local function onSaveSettings(player: Player, values: any)
	local profile = profiles[player]
	if not profile or type(values) ~= "table" then
		return
	end
	local now = os.clock()
	if now - (lastSettingsSave[player] or 0) < SettingsConfig.SaveInterval then
		return
	end
	lastSettingsSave[player] = now
	for id, value in values do
		if type(id) == "string" then
			local clean = SettingsConfig.sanitize(id, value)
			if clean ~= nil then
				profile.Settings[id] = clean
				player:SetAttribute(`Setting_{id}`, clean)
			end
		end
	end
end

local function load(player: Player)
	local profile = defaultProfile()
	local ok = false
	if store then
		for attempt = 1, 3 do
			local success, result = pcall(function()
				return (store :: DataStore):GetAsync(keyFor(player))
			end)
			if success then
				ok = true
				if type(result) == "table" then
					for k, v in result do
						if (profile :: any)[k] ~= nil and type(v) == type((profile :: any)[k]) then
							(profile :: any)[k] = v
						end
					end
				end
				break
			end
			warn(`[ProfileService] load attempt {attempt} failed for {player.Name}: {result}`)
			task.wait(attempt)
		end
	end
	if player.Parent ~= Players then
		return
	end
	profiles[player] = profile
	loaded[player] = ok
	publish(player)
end

local function save(player: Player)
	local profile = profiles[player]
	if not profile or not store or not loaded[player] then
		return
	end
	local data = table.clone(profile)
	local success, err = pcall(function()
		(store :: DataStore):SetAsync(keyFor(player), data, { player.UserId })
	end)
	if not success then
		warn(`[ProfileService] save failed for {player.Name}: {err}`)
	end
end

function ProfileService:Get(player: Player): Profile?
	return profiles[player]
end

function ProfileService:Increment(player: Player, stat: string, amount: number?)
	local profile = profiles[player] :: any
	if profile and type(profile[stat]) == "number" then
		profile[stat] += amount or 1
	end
	self:Progress(player, stat, amount)
end

-- Advances today's challenges that count `key` (see ChallengeConfig) and awards XP on completion.
function ProfileService:Progress(player: Player, key: string, amount: number?)
	local profile = profiles[player]
	if not profile then
		return
	end
	ensureChallengeDay(profile)
	local changed = false
	for _, id in ChallengeConfig.forDay(profile.Challenges.Day) do
		local def = ChallengeConfig.ById[id]
		if def.Key == key and not profile.Challenges.Done[id] then
			local value = (profile.Challenges.Progress[id] or 0) + (amount or 1)
			profile.Challenges.Progress[id] = value
			changed = true
			if value >= def.Goal then
				profile.Challenges.Done[id] = true
				self:AddXp(player, def.Xp, `Challenge: {def.Text}`)
			end
		end
	end
	if changed then
		publishChallenges(player, profile)
	end
end

function ProfileService:AddXp(player: Player, amount: number, reason: string)
	local profile = profiles[player]
	if not profile or amount <= 0 then
		return
	end
	profile.XP += amount
	local leveledUp = false
	while profile.Level < ProgressionConfig.MaxLevel and profile.XP >= ProgressionConfig.xpToNext(profile.Level) do
		profile.XP -= ProgressionConfig.xpToNext(profile.Level)
		profile.Level += 1
		leveledUp = true
	end
	publish(player)
	Remotes.event(Remotes.Names.Notify):FireClient(player, "XP", {
		Amount = amount,
		Reason = reason,
		Level = profile.Level,
		LeveledUp = leveledUp,
	})
end

-- Select a cosmetic strain (validated against level). Applies on next spawn.
local function onRequestStrain(player: Player, team: any, id: any): (boolean, string)
	local profile = profiles[player]
	if not profile or (team ~= "Immune" and team ~= "Pathogen") or type(id) ~= "string" then
		return false, "Invalid request"
	end
	local strain = CosmeticsConfig.find(team, id)
	if not strain then
		return false, "Unknown strain"
	end
	if profile.Level < strain.Level then
		return false, `Unlocks at level {strain.Level}`
	end
	(profile :: any)[`Strain{team}`] = id
	publish(player)
	return true, `{strain.Name} equipped — applies on next spawn`
end

function ProfileService:Init()
	Remotes.func(Remotes.Names.RequestStrain).OnServerInvoke = onRequestStrain
	Remotes.event(Remotes.Names.SaveSettings).OnServerEvent:Connect(onSaveSettings)
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(ProgressionConfig.DataStoreName)
	end)
	if ok then
		store = result
	elseif not storeWarned then
		storeWarned = true
		warn(`[ProfileService] DataStores unavailable, progress won't be saved this session: {result}`)
	end

	Players.PlayerAdded:Connect(load)
	Players.PlayerRemoving:Connect(function(player)
		save(player)
		profiles[player] = nil
		loaded[player] = nil
		lastSettingsSave[player] = nil
	end)
	game:BindToClose(function()
		local threads = {}
		for _, player in Players:GetPlayers() do
			table.insert(threads, task.spawn(save, player))
		end
		task.wait(2)
	end)
end

function ProfileService:Start()
	for _, player in Players:GetPlayers() do
		if not profiles[player] then
			task.spawn(load, player)
		end
	end

	task.spawn(function()
		while true do
			task.wait(ProgressionConfig.AutosaveInterval)
			for _, player in Players:GetPlayers() do
				task.spawn(save, player)
			end
		end
	end)

	local Xp = ProgressionConfig.Xp

	local okDamage, damageService = pcall(Loader.get, "DamageService")
	if okDamage and damageService and damageService.Killed then
		damageService.Killed:Connect(function(victim: Player?, killer: Player?, _weaponId: any, assisters: { Player }?)
			if victim == nil then
				return
			end
			self:Increment(victim, "Deaths")
			if killer and killer ~= victim then
				self:Increment(killer, "Kills")
				local killerTeam = killer:GetAttribute("Team")
				if killerTeam == "Immune" or killerTeam == "Pathogen" then
					self:Progress(killer, `Kills{killerTeam}`)
				end
				self:AddXp(killer, Xp.Kill, "Elimination")
			end
			if type(assisters) == "table" then
				for _, assister in assisters do
					if typeof(assister) == "Instance" and assister:IsA("Player") and assister ~= killer then
						self:Increment(assister, "Assists")
						self:AddXp(assister, Xp.Assist, "Assist")
					end
				end
			end
		end)
	end

	local ObjectiveService = Loader.get("ObjectiveService")
	ObjectiveService.ObjectiveCompleted:Connect(function(_index: number, def: any, inZone: { Player }?)
		local list: { Player } = if type(inZone) == "table" then inZone else {}
		for _, player in list do
			self:Increment(player, "ObjectivesCaptured")
			self:AddXp(player, Xp.ObjectiveCapture, if def.Kind == "Core" then "Core destroyed" else "Objective captured")
		end
	end)

	local MatchService = Loader.get("MatchService")
	MatchService.MatchEnded:Connect(function(winner: string)
		for _, player in Players:GetPlayers() do
			local team = player:GetAttribute("Team")
			if team == "Immune" or team == "Pathogen" then
				self:Increment(player, "Matches")
				if team == winner then
					self:Increment(player, "Wins")
					self:AddXp(player, Xp.MatchWin, "Victory")
				else
					self:Increment(player, "Losses")
					self:AddXp(player, Xp.MatchLoss, "Match complete")
				end
			end
		end
	end)
	MatchService.StageWon:Connect(function()
		for _, player in Players:GetPlayers() do
			if player:GetAttribute("Team") == GameConfig.AttackingTeam then
				self:AddXp(player, Xp.StageWin, "Stage breached")
				self:Progress(player, "StagesWon")
			end
		end
	end)
end

return ProfileService
