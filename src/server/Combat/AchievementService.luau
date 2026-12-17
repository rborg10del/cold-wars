--!strict
--[[
	AchievementService (ModuleScript, ServerScriptService.Server.Combat.AchievementService)
	Auto-loaded. Lifetime achievements (Shared/Weapons/Achievements) and the CAREER data.

	  * Counts combat counters into the profile field Counters: Headshots, DamageDealt,
	    UltimatesUsed, InfectionSurvivals, Kills_<category>.
	  * Mirrors those counts into ProfileService:Progress (same key names) so the
	    foundation's daily challenges can use them.
	  * Checks achievements after each change; unlocks pay XP once (profile field
	    Achievements) and send CombatFeedback "unlock".
	  * GetCareer (RemoteFunction) returns the player's own stats, counters, achievements
	    and per-weapon stats for the CAREER view.

	API:
		AchievementService:Bump(player, counter, amount?)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local Achievements = require(Shared.Weapons.Achievements)
local Melee = require(Shared.Weapons.Melee)
local CombatUtil = require(script.Parent.CombatUtil)

local AchievementService = { Priority = 62 }

local feedbackRemote: RemoteEvent
local careerRate = CombatUtil.rateLimiter(1, 3)

local function profiles(): any
	local ok, ProfileService = pcall(Loader.get, "ProfileService")
	return if ok then ProfileService else nil
end

local function profileOf(player: Player): any
	local ps = profiles()
	local profile = ps and ps:Get(player)
	if profile then
		if type(profile.Counters) ~= "table" then
			profile.Counters = {}
		end
		if type(profile.Achievements) ~= "table" then
			profile.Achievements = {}
		end
	end
	return profile
end

local function counterValue(profile: any, counter: string): number
	local v = if Achievements.ProfileStats[counter] then profile[counter] else profile.Counters[counter]
	return if type(v) == "number" then v else 0
end

local function check(player: Player)
	local profile = profileOf(player)
	if not profile then
		return
	end
	for _, a in Achievements.List do
		if not profile.Achievements[a.Id] and counterValue(profile, a.Counter) >= a.Target then
			profile.Achievements[a.Id] = true
			feedbackRemote:FireClient(player, "unlock", { text = `ACHIEVEMENT · {a.Name}` })
			local ps = profiles()
			if ps then
				ps:AddXp(player, a.Xp, `Achievement: {a.Name}`)
			end
		end
	end
end

function AchievementService:Bump(player: Player, counter: string, amount: number?)
	local profile = profileOf(player)
	if not profile then
		return
	end
	local n = amount or 1
	profile.Counters[counter] = (profile.Counters[counter] or 0) + n
	local ps = profiles()
	if ps and ps.Progress then
		ps:Progress(player, counter, n)
	end
	check(player)
end

local pendingDamage: { [Player]: number } = {}

local function flushDamage()
	local ps = profiles()
	for player, amount in pendingDamage do
		pendingDamage[player] = nil
		if ps and ps.Progress and player.Parent then
			ps:Progress(player, "DamageDealt", math.floor(amount))
		end
	end
end

local function career(player: Player): any
	if not careerRate(player) then
		return nil
	end
	local profile = profileOf(player)
	if not profile then
		return nil
	end
	local stats = {}
	for _, key in { "Level", "Kills", "Deaths", "Assists", "Wins", "Losses", "Matches", "ObjectivesCaptured" } do
		stats[key] = if type(profile[key]) == "number" then profile[key] else 0
	end
	local counters = table.clone(profile.Counters)
	for key: string in Achievements.ProfileStats :: { [string]: any } do
		counters[key] = stats[key] or 0
	end
	return {
		stats = stats,
		counters = counters,
		achievements = table.clone(profile.Achievements),
		weapons = if type(profile.WeaponStats) == "table" then profile.WeaponStats else {},
	}
end

function AchievementService:Init()
	feedbackRemote = Remotes.event(Remotes.Names.CombatFeedback)
	Remotes.func(Remotes.Names.GetCareer).OnServerInvoke = career
end

function AchievementService:Start()
	task.spawn(function()
		while true do
			task.wait(2)
			flushDamage()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		pendingDamage[player] = nil
	end)
	local DamageService = Loader.get("DamageService")
	DamageService.KillCredited:Connect(function(killer: Player, weaponId: string, zone: string?)
		local def = WeaponRegistry.get(weaponId)
		if zone == "Head" then
			self:Bump(killer, "Headshots")
		end
		local suffix = if def
			then Achievements.CategoryCounter[def.category]
			elseif Melee.ById[weaponId] then "Melee"
			else nil
		if suffix then
			self:Bump(killer, `Kills_{suffix}`)
		end
		-- profile Kills is incremented by ProfileService on the same death; check after it
		task.defer(check, killer)
	end)
	DamageService.Damaged:Connect(function(victim: Model, attacker: Player?, amount: number)
		if attacker and attacker.Character ~= victim and victim:GetAttribute("Team") ~= "Dummy" then
			local profile = profileOf(attacker)
			if profile then
				-- no per-hit achievement check (cheap); checked on kills / match end
				profile.Counters.DamageDealt = (profile.Counters.DamageDealt or 0) + amount
				-- daily-challenge progress is batched (Progress re-publishes a JSON attribute)
				pendingDamage[attacker] = (pendingDamage[attacker] or 0) + amount
			end
		end
	end)
	local okMatch, MatchService = pcall(Loader.get, "MatchService")
	if okMatch and MatchService and MatchService.MatchEnded then
		MatchService.MatchEnded:Connect(function(winner: string, _reason: string, mode: string?)
			for _, player in Players:GetPlayers() do
				if mode == "Infection" and winner == "Immune" and player:GetAttribute("Team") == "Immune" then
					self:Bump(player, "InfectionSurvivals")
				end
				task.defer(check, player)
			end
		end)
	end
end

return AchievementService
