--!strict
--[[
	SurvivalService (ModuleScript, ServerScriptService.Server.Services.SurvivalService)

	Survival mode: every player defends as the Immune System against waves of
	Pathogen combat bots (BotService, weapons thread). Bots march on the map's
	final core. Each bot standing in the core zone with no defender inside drains
	the host's vitality; at 0 the host falls (defeat cinematic). Survive all
	waves to win.

	Replicated Match attributes: Wave, WaveCount, HostVitality, HostVitalityMax,
	BotsRemaining.

	API (MatchService drives it):
		SurvivalService:Run(mapData): (won: boolean)   -- yields until the mode ends
		SurvivalService:Stop()
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Loader = require(Shared.Util.Loader)
local Remotes = require(Shared.Net.Remotes)

local Zones = require(script.Parent.Parent.Match.Zones)

local SurvivalService = {
	Priority = 32,
}

local running = false

local function notifyAll(kind: string, payload: any)
	Remotes.event(Remotes.Names.Notify):FireAllClients(kind, payload)
end

function SurvivalService:Stop()
	running = false
	local ok, bots = pcall(Loader.get, "BotService")
	if ok and bots then
		bots:DespawnAll("Pathogen")
	end
end

function SurvivalService:Run(data: any): boolean
	local okBots, bots = pcall(Loader.get, "BotService")
	if not okBots or not bots then
		warn("[SurvivalService] BotService missing; Survival can't run")
		return true
	end
	local config = GameConfig.Survival
	local match = ReplicatedStorage:WaitForChild("Match")
	local MapService = Loader.get("MapService")

	-- The defended core = the map's final objective.
	local core: any = nil
	for _, objective in data.Objectives or {} do
		if objective.Kind == "Core" then
			core = objective
		end
	end
	if not core then
		warn("[SurvivalService] map has no Core objective")
		return true
	end
	local botSpawns = (data.ArenaSpawns and data.ArenaSpawns.Pathogen) or (data.Spawns and data.Spawns.Pathogen) or {}

	running = true
	local vitality = config.HostVitality
	match:SetAttribute("WaveCount", config.Waves)
	match:SetAttribute("HostVitality", vitality)
	match:SetAttribute("HostVitalityMax", config.HostVitality)
	-- Defenders spawn around the core.
	local defenderSpawns = {}
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		local p = core.Position + Vector3.new(math.cos(a) * (core.Radius + 12), 2, math.sin(a) * (core.Radius + 12))
		table.insert(defenderSpawns, CFrame.lookAt(p, Vector3.new(core.Position.X, p.Y, core.Position.Z + 100)))
	end
	MapService:SetSpawns("Immune", defenderSpawns)

	for wave = 1, config.Waves do
		if not running then
			return false
		end
		match:SetAttribute("Wave", wave)
		local count = math.min(config.BotsFirstWave + (wave - 1) * config.BotsPerWave, config.MaxBots)
		notifyAll("StageStart", { Index = wave, Count = config.Waves, Title = `WAVE {wave}`, Subtitle = `{count} pathogens incoming` })

		local classes = { "Influenza", "Swarm", "Bacterium" }
		local tier = "Regular"
		for _, step in config.TierByWave do
			if wave >= step.FromWave then
				tier = step.Tier
			end
		end
		local elites = if wave == config.Waves then config.FinalWaveElites else 0
		for i = 1, count do
			local spawnCFrame = if #botSpawns > 0 then botSpawns[(i - 1) % #botSpawns + 1] else nil
			if spawnCFrame then
				spawnCFrame += Vector3.new(math.random(-6, 6), 3, math.random(-6, 6))
			end
			local botTier = if i <= elites then "Elite" else tier
			pcall(bots.Spawn, bots, "Pathogen", spawnCFrame, classes[(i - 1) % #classes + 1], false, botTier)
			if i % 4 == 0 then
				task.wait(0.5) -- stagger spawns
			end
		end
		Zones.setBotGoal("Pathogen", core.Position)

		-- Fight until the wave is cleared, the host falls, or time runs out.
		local waveEnds = os.clock() + config.WaveTimeLimit
		local cleared = false
		while running do
			task.wait(0.5)
			local remaining = bots:Count("Pathogen")
			match:SetAttribute("BotsRemaining", remaining)
			local occupants = Zones.occupants(core.Position, core.Radius, core.Height or 40)
			if occupants.Pathogen > 0 and occupants.Immune == 0 then
				vitality = math.max(0, vitality - occupants.Pathogen * config.DrainPerBotPerSecond * 0.5)
				match:SetAttribute("HostVitality", math.floor(vitality))
			end
			if vitality <= 0 then
				self:Stop()
				return false
			end
			if remaining == 0 or os.clock() > waveEnds or #Players:GetPlayers() == 0 then
				cleared = remaining == 0
				break
			end
		end
		bots:DespawnAll("Pathogen")
		if cleared then
			local profiles = Loader.get("ProfileService")
			for _, player in Players:GetPlayers() do
				profiles:Progress(player, "SurvivalWaves")
			end
		end

		if wave < config.Waves then
			notifyAll("ObjectiveCaptured", { Index = wave, Name = `Wave {wave} cleared`, Kind = "Wave" })
			task.wait(config.Intermission)
		end
	end
	running = false
	return true
end

return SurvivalService
