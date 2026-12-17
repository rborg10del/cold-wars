--!strict
--[[
	ArmoryService (ModuleScript, ServerScriptService.Server.Combat.ArmoryService)
	Auto-loaded. Weapon skins and per-weapon stats.

	  * Per-weapon stats (kills, headshots) are counted from DamageService.KillCredited
	    and saved in the player profile (ProfileService, field WeaponStats).
	  * Skin choices are saved in the profile (field WeaponSkins) and validated against
	    WeaponSkins unlock rules (level / kills with that weapon).
	  * Published as player attributes: Skin_<weaponId> (skin id), WKills_<weaponId>.
	  * Reaching a mastery threshold sends CombatFeedback "unlock".

	Remote: RequestWeaponSkin (RemoteFunction): (weaponId, skinId) -> (ok, message)

	API:
		ArmoryService:GetWeaponStats(player, weaponId) -> { K, H, S?, A? }
		ArmoryService:RecordShot(player, weaponId, hit)   -- hitscan trigger pulls (WeaponService)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local WeaponSkins = require(Shared.Weapons.WeaponSkins)

local ArmoryService = { Priority = 60 }

type Stats = { K: number, H: number, S: number?, A: number? } -- kills, headshot kills, shots, shots that hit

local feedbackRemote: RemoteEvent
local published: { [Player]: boolean } = {}

local function profileOf(player: Player): any
	local ok, ProfileService = pcall(Loader.get, "ProfileService")
	if not ok or not ProfileService then
		return nil
	end
	local profile = ProfileService:Get(player)
	if profile then
		-- profiles saved before these fields existed
		if type(profile.WeaponSkins) ~= "table" then
			profile.WeaponSkins = {}
		end
		if type(profile.WeaponStats) ~= "table" then
			profile.WeaponStats = {}
		end
	end
	return profile
end

local function statsOf(profile: any, weaponId: string): Stats
	local s = profile.WeaponStats[weaponId]
	if type(s) ~= "table" then
		s = { K = 0, H = 0 }
		profile.WeaponStats[weaponId] = s
	end
	return s
end

local function publish(player: Player, profile: any)
	for _, def in WeaponRegistry.all() do
		local stats = profile.WeaponStats[def.id]
		local kills = if type(stats) == "table" and type(stats.K) == "number" then stats.K else 0
		player:SetAttribute(WeaponSkins.killsAttribute(def.id), kills)
		local skinId = profile.WeaponSkins[def.id]
		local skin = WeaponSkins.get(skinId)
		-- drop choices that no longer exist or are no longer unlocked (rules changed)
		if skin and not WeaponSkins.isUnlockedFor(player, def.id, skin) then
			skin = nil
		end
		player:SetAttribute(WeaponSkins.attribute(def.id), if skin then skin.Id else nil)
	end
	published[player] = true
end

-- Profiles load asynchronously; publish as soon as one exists.
local function waitAndPublish(player: Player)
	for _ = 1, 60 do
		if player.Parent ~= Players then
			return
		end
		local profile = profileOf(player)
		if profile then
			publish(player, profile)
			return
		end
		task.wait(0.5)
	end
end

local function onKill(killer: Player, weaponId: string, zone: string?)
	if not WeaponRegistry.get(weaponId) then
		return -- abilities, zones without a weapon, etc.
	end
	local profile = profileOf(killer)
	if not profile then
		return
	end
	local stats = statsOf(profile, weaponId)
	local before = stats.K
	stats.K += 1
	if zone == "Head" then
		stats.H += 1
	end
	killer:SetAttribute(WeaponSkins.killsAttribute(weaponId), stats.K)
	for _, skin in WeaponSkins.list(WeaponRegistry.require(weaponId).faction) do
		if skin.Kills and before < skin.Kills and stats.K >= skin.Kills then
			local def = WeaponRegistry.require(weaponId)
			feedbackRemote:FireClient(killer, "unlock", { text = `{skin.Name} finish · {def.displayName}` })
		end
	end
end

local function onRequestSkin(player: Player, weaponId: any, skinId: any): (boolean, string)
	if type(weaponId) ~= "string" or type(skinId) ~= "string" then
		return false, "Invalid request"
	end
	local def = WeaponRegistry.get(weaponId)
	local skin = WeaponSkins.get(skinId)
	if not def or not skin then
		return false, "Unknown weapon or finish"
	end
	if skin.Faction and skin.Faction ~= def.faction then
		return false, "Wrong faction"
	end
	if not WeaponSkins.isUnlockedFor(player, weaponId, skin) then
		return false, `Unlocks at {WeaponSkins.requirement(skin)}`
	end
	local profile = profileOf(player)
	if not profile then
		return false, "Profile still loading"
	end
	profile.WeaponSkins[weaponId] = if skin.Id == WeaponSkins.DefaultId then nil else skin.Id
	player:SetAttribute(WeaponSkins.attribute(weaponId), if skin.Id == WeaponSkins.DefaultId then nil else skin.Id)
	local ok, WeaponService = pcall(Loader.get, "WeaponService")
	if ok and WeaponService then
		WeaponService:RefreshWorldModel(player, weaponId)
	end
	return true, `{skin.Name} equipped`
end

function ArmoryService:RecordShot(player: Player, weaponId: string, hit: boolean)
	local profile = profileOf(player)
	if not profile then
		return
	end
	local stats = statsOf(profile, weaponId)
	stats.S = (stats.S or 0) + 1
	if hit then
		stats.A = (stats.A or 0) + 1
	end
end

function ArmoryService:GetWeaponStats(player: Player, weaponId: string): Stats
	local profile = profileOf(player)
	if not profile then
		return { K = 0, H = 0 }
	end
	return table.clone(statsOf(profile, weaponId))
end

function ArmoryService:Init()
	feedbackRemote = Remotes.event(Remotes.Names.CombatFeedback)
	Remotes.func(Remotes.Names.RequestWeaponSkin).OnServerInvoke = onRequestSkin
end

function ArmoryService:Start()
	Loader.get("DamageService").KillCredited:Connect(onKill)
	Players.PlayerAdded:Connect(function(player)
		task.spawn(waitAndPublish, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		published[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(waitAndPublish, player)
	end
end

return ArmoryService
