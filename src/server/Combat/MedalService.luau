--!strict
--[[
	MedalService (ModuleScript, ServerScriptService.Server.Combat.MedalService)
	Auto-loaded. Awards kill medals (Shared/Weapons/Medals) to players:
	multi-kills (chain within MultiKillWindow), kill streaks (reset on death),
	revenge (kill your last killer), shutdown (end a 5+ streak), long shot,
	melee backstab, and the match's first kill. Each medal sends
	CombatFeedback("medal", { id, name, xp }) and adds XP via ProfileService.
	Player attribute "Streak" (number) is published for the HUD/scoreboard.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Medals = require(Shared.Weapons.Medals)
local Melee = require(Shared.Weapons.Melee)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local MedalService = { Priority = 75 }

type Track = { chain: number, lastKill: number, streak: number, lastKiller: Player? }

local tracks: { [Player]: Track } = {}
local firstBloodDone = false
local feedbackRemote: RemoteEvent

local function track(player: Player): Track
	local t = tracks[player]
	if not t then
		t = { chain = 0, lastKill = -math.huge, streak = 0, lastKiller = nil }
		tracks[player] = t
	end
	return t
end

local function award(player: Player, id: string)
	local medal = Medals.ById[id]
	if not medal then
		return
	end
	feedbackRemote:FireClient(player, "medal", { id = id, name = medal.Name, xp = medal.Xp })
	local ok, profiles = pcall(Loader.get, "ProfileService")
	if ok and profiles and profiles.AddXp then
		profiles:AddXp(player, medal.Xp, `Medal: {medal.Name}`)
	end
end

local function rootOf(model: Model?): BasePart?
	return if model then model:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

-- First Infection only counts during a live stage (not the lobby / Proving Grounds).
local function inMatch(): boolean
	local ok, MatchService = pcall(Loader.get, "MatchService")
	return ok and MatchService ~= nil and MatchService.GetPhase ~= nil and MatchService:GetPhase() == "Stage"
end

local function onKill(killer: Player, weaponId: string, zone: string?, victim: Model)
	local now = os.clock()
	local t = track(killer)
	local victimPlayer = Players:GetPlayerFromCharacter(victim)

	if not firstBloodDone and inMatch() then
		firstBloodDone = true
		award(killer, "FirstBlood")
	end

	t.chain = if now - t.lastKill <= Medals.MultiKillWindow then t.chain + 1 else 1
	t.lastKill = now
	local chainMedal = Medals.forChain(t.chain)
	if chainMedal then
		award(killer, chainMedal)
	end

	t.streak += 1
	killer:SetAttribute("Streak", t.streak)
	local streakMedal = Medals.StreakAt[t.streak]
	if streakMedal then
		award(killer, streakMedal)
	end

	if victimPlayer and t.lastKiller == victimPlayer then
		t.lastKiller = nil
		award(killer, "Revenge")
	end

	local victimStreak = if victimPlayer then track(victimPlayer).streak else 0
	if victimStreak >= Medals.ShutdownStreak then
		award(killer, "Shutdown")
	end

	if Melee.ById[weaponId] and zone == "Back" then
		award(killer, "Backstab")
	else
		local a, b = rootOf(killer.Character), rootOf(victim)
		if a and b and (a.Position - b.Position).Magnitude >= Medals.LongShotDistance then
			award(killer, "LongShot")
		end
	end
end

function MedalService:ResetMatch()
	firstBloodDone = false
	for player, t in tracks do
		t.chain, t.streak, t.lastKiller = 0, 0, nil
		player:SetAttribute("Streak", 0)
	end
end

function MedalService:Init()
	feedbackRemote = Remotes.event(Remotes.Names.CombatFeedback)
end

function MedalService:Start()
	local DamageService = Loader.get("DamageService")
	DamageService.KillCredited:Connect(onKill)
	-- victim side: streak ends, remember who to take revenge on
	DamageService.Killed:Connect(function(victimPlayer: Player, killer: Player?)
		local t = track(victimPlayer)
		t.streak = 0
		t.chain = 0
		victimPlayer:SetAttribute("Streak", 0)
		if killer and killer ~= victimPlayer then
			t.lastKiller = killer
		end
	end)
	local okMatch, MatchService = pcall(Loader.get, "MatchService")
	if okMatch and MatchService and MatchService.MatchEnded then
		MatchService.MatchEnded:Connect(function()
			MedalService:ResetMatch()
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		tracks[player] = nil
		for _, t in tracks do
			if t.lastKiller == player then
				t.lastKiller = nil
			end
		end
	end)
end

return MedalService
