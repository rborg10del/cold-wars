--!strict
--[[
	BotFillService (ModuleScript, ServerScriptService.Server.Services.BotFillService)
	Auto-loaded. Keeps both sides at TeamConfig.TeamSize (15 v 15): every seat not taken
	by a real player is held by a combat bot from the weapons BotService.

	Active only in TeamConfig.BotFillModes (Invasion, Domination, Elimination) during the
	StageIntro and Stage phases. Bots are cleared in the lobby, between stages (the map is
	rebuilt) and on the end screen. When a player joins or switches sides, a bot leaves
	that side; when a player leaves, a bot takes the seat.

	Seats: each team has a list of seats { model?, respawnAt }. The service owns respawning
	(bots are spawned with respawn = false) so it can shrink a team cleanly. Bot classes
	cycle through Loadouts.Classes[team] so every class's gun shows up on the field.

	API:
		BotFillService:Count(team?) -> number   -- living fill bots
		BotFillService:IsActive() -> boolean
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Loader = require(Shared.Util.Loader)
local TeamConfig = require(Shared.Config.TeamConfig)

local BotFillService = {
	Priority = 160, -- after BotService (150) and MatchService (40)
}

type Seat = { model: Model?, respawnAt: number }

local seats: { [string]: { Seat } } = { Immune = {}, Pathogen = {} }
local classCursor: { [string]: number } = { Immune = 0, Pathogen = 0 }
local active = false
local tickCount = 0
local generation = 0 -- bumps on every clear so stale spawns are discarded

local function botService(): any
	local ok, service = pcall(Loader.get, "BotService")
	return if ok then service else nil
end

local function classList(team: string): { string }
	local list = {}
	local ok, Loadouts = pcall(function()
		return require(Shared.Weapons.Loadouts) :: any
	end)
	local classes = ok and Loadouts and Loadouts.Classes and Loadouts.Classes[team]
	if classes then
		for name in classes do
			table.insert(list, name)
		end
		table.sort(list)
	end
	return list
end

local function nextClass(team: string): string?
	local list = classList(team)
	if #list == 0 then
		return nil
	end
	classCursor[team] = classCursor[team] % #list + 1
	return list[classCursor[team]]
end

local function alive(seat: Seat): boolean
	local model = seat.model
	if not model or not model.Parent then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function humans(team: string): number
	local n = 0
	for _, player in Players:GetPlayers() do
		-- players parked in the lobby (Deployed == false) don't hold a seat on the field
		if player:GetAttribute("Team") == team and player:GetAttribute("Deployed") ~= false then
			n += 1
		end
	end
	return n
end

local function clear()
	generation += 1
	for _, list in seats do
		for _, seat in list do
			local model = seat.model
			if model and model.Parent then
				model:Destroy()
			end
		end
		table.clear(list)
	end
end

-- Seats wanted per team, scaled down together if the total would exceed MaxFillBots.
local function wanted(): { [string]: number }
	local result: { [string]: number } = {}
	local total = 0
	for _, team in TeamConfig.Order do
		result[team] = math.max(0, TeamConfig.TeamSize - humans(team))
		total += result[team]
	end
	if total > TeamConfig.MaxFillBots then
		local scale = TeamConfig.MaxFillBots / total
		for team, n in result do
			result[team] = math.floor(n * scale)
		end
	end
	return result
end

local function reconcile()
	local bots = botService()
	if not bots then
		return
	end
	local now = os.clock()
	local want = wanted()
	for _, team in TeamConfig.Order do
		local list = seats[team]
		-- Too many seats: drop dead/pending ones first, then remove living bots.
		while #list > want[team] do
			local index = #list
			for i, seat in list do
				if not alive(seat) then
					index = i
					break
				end
			end
			local seat = table.remove(list, index) :: Seat
			if seat.model and seat.model.Parent then
				seat.model:Destroy()
			end
		end
		while #list < want[team] do
			table.insert(list, { model = nil, respawnAt = now })
		end
	end

	-- Fill empty seats, alternating sides so both teams grow together.
	local ready: { [string]: { Seat } } = {}
	for _, team in TeamConfig.Order do
		ready[team] = {}
		for _, seat in seats[team] do
			if alive(seat) then
				continue
			end
			if seat.model then
				-- died: wait BotFillRespawnTime before the seat respawns
				seat.model = nil
				seat.respawnAt = now + TeamConfig.BotFillRespawnTime
			end
			if now >= seat.respawnAt then
				table.insert(ready[team], seat)
			end
		end
	end
	local budget = TeamConfig.BotFillPerTick
	local round = 1
	tickCount += 1
	local order = if tickCount % 2 == 0 then TeamConfig.Order else { TeamConfig.Order[2], TeamConfig.Order[1] } -- who goes first alternates each tick
	while budget > 0 do
		local spawned = false
		for _, team in order do
			local seat = ready[team][round]
			if budget <= 0 or not seat then
				continue
			end
			budget -= 1
			spawned = true
			local gen = generation
			local ok, model = pcall(bots.Spawn, bots, team, nil, nextClass(team), false, TeamConfig.BotFillTier)
			if ok and typeof(model) == "Instance" and model:IsA("Model") then
				if gen ~= generation or not active then
					model:Destroy()
				else
					model:SetAttribute("FillBot", true)
					seat.model = model
				end
			else
				warn(`[BotFillService] spawn failed: {model}`)
				seat.respawnAt = now + TeamConfig.BotFillRespawnTime
			end
		end
		if not spawned then
			break
		end
		round += 1
	end
end

function BotFillService:Count(team: string?): number
	local n = 0
	for id, list in seats do
		if team == nil or team == id then
			for _, seat in list do
				if alive(seat) then
					n += 1
				end
			end
		end
	end
	return n
end

function BotFillService:IsActive(): boolean
	return active
end

local function shouldBeActive(): boolean
	if not TeamConfig.FillWithBots then
		return false
	end
	local match = ReplicatedStorage:FindFirstChild("Match")
	if not match then
		return false
	end
	local phase = match:GetAttribute("Phase")
	local mode = match:GetAttribute("Mode")
	return (phase == "StageIntro" or phase == "Stage")
		and type(mode) == "string"
		and TeamConfig.BotFillModes[mode] == true
end

function BotFillService:Init() end

function BotFillService:Start()
	local MatchService = Loader.get("MatchService")
	MatchService.PhaseChanged:Connect(function(phase: string)
		-- A new stage rebuilds the map: start every stage with fresh bots at the spawns.
		if phase == "StageIntro" or not shouldBeActive() then
			clear()
		end
		active = shouldBeActive()
	end)
	task.spawn(function()
		while true do
			task.wait(TeamConfig.BotFillTickInterval)
			active = shouldBeActive()
			if active then
				local ok, err = pcall(reconcile)
				if not ok then
					warn(`[BotFillService] {err}`)
				end
			end
		end
	end)
end

return BotFillService
