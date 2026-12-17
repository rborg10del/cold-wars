--!strict
--[[
	ScoreboardController (ModuleScript, StarterPlayerScripts.Client.Controllers.ScoreboardController)

	Scoreboard (hold Tab) and match-end screen. Replaces Roblox's default player list.
	- Two columns: your team on the left, enemies on the right, sorted by kills.
	- Reads player attributes Kills / Deaths / Assists (set by the combat system) and
	  match attributes from ReplicatedStorage.Match.
	- During the "End" phase (after the host-defeat cinematic, if any) it opens
	  automatically with the result and the match MVP.

	ScreenGui: PlayerGui.Scoreboard.
]]

local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TeamConfig = require(Shared.Config.TeamConfig)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local ScoreboardController = {
	Priority = 55,
}

local gui: ScreenGui
local challengeBar: Frame? = nil
local panel: Frame
local title: TextLabel
local subtitle: TextLabel
local columns: { Frame } = {}
local held = false
local endScreenUntil = 0
local match: Folder

local function stat(p: Player, name: string): number
	local v = p:GetAttribute(name)
	return if type(v) == "number" then v else 0
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Font = Enum.Font.GothamMedium
	l.TextSize = 16
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Scoreboard"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(820, 460)
	panel.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
	panel.BackgroundTransparency = 0.15
	panel.Parent = gui
	Instance.new("UICorner").Parent = panel

	title = text(panel, { Size = UDim2.new(1, 0, 0, 44), Font = Enum.Font.GothamBlack, TextSize = 28 })
	subtitle = text(panel, { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 22), TextSize = 15, TextColor3 = Color3.fromRGB(190, 190, 200) })

	for i = 1, 2 do
		local col = Instance.new("Frame")
		col.Position = UDim2.new(if i == 1 then 0.02 else 0.51, 0, 0, 72)
		col.Size = UDim2.new(0.47, 0, 1, -84)
		col.BackgroundTransparency = 1
		col.Parent = panel
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 3)
		layout.Parent = col
		columns[i] = col
	end

	-- Daily challenges (ProfileService publishes the "Challenges" JSON attribute).
	local challenges = Instance.new("Frame")
	challenges.Name = "Challenges"
	challenges.AnchorPoint = Vector2.new(0.5, 0)
	challenges.Position = UDim2.new(0.5, 0, 0.5, 238)
	challenges.Size = UDim2.fromOffset(820, 34)
	challenges.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
	challenges.BackgroundTransparency = 0.15
	challenges.Parent = gui
	Instance.new("UICorner").Parent = challenges
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 18)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = challenges
	challengeBar = challenges
end

local function refreshChallenges()
	if not challengeBar then
		return
	end
	for _, child in challengeBar:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local raw = player:GetAttribute("Challenges")
	local ok, list = pcall(function()
		return HttpService:JSONDecode(if type(raw) == "string" then raw else "[]")
	end)
	if not ok or type(list) ~= "table" then
		return
	end
	local header = text(challengeBar, { Size = UDim2.fromOffset(130, 30), TextSize = 13, Font = Enum.Font.GothamBlack, Text = "DAILY CHALLENGES" })
	header.LayoutOrder = 0
	for i, c in list do
		local done = c.Done == true
		local l = text(challengeBar, {
			Size = UDim2.fromOffset(200, 30),
			TextSize = 12,
			TextWrapped = true,
			TextColor3 = if done then Color3.fromRGB(120, 230, 140) else Color3.fromRGB(225, 230, 238),
			Text = if done then `✓ {c.Text}` else `{c.Text}  {c.Progress}/{c.Goal}  (+{c.Xp} XP)`,
		})
		l.LayoutOrder = i
	end
end

local function row(parent: Instance, order: number, values: { string }, color: Color3, bold: boolean, highlight: boolean)
	local frame = Instance.new("Frame")
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, 0, 0, 26)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = if highlight then 0.55 else 0.85
	frame.Parent = parent
	local widths = { 0.55, 0.15, 0.15, 0.15 }
	local x = 0
	for i, value in values do
		text(frame, {
			Position = UDim2.new(x, if i == 1 then 8 else 0, 0, 0),
			Size = UDim2.new(widths[i], 0, 1, 0),
			Text = value,
			Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium,
			TextXAlignment = if i == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		x += widths[i]
	end
end

local function refresh()
	local myTeam = (player:GetAttribute("Team") or "Immune") :: string
	local teams = { myTeam, TeamConfig.opposite(myTeam :: any) }
	local phase = match:GetAttribute("Phase")
	local isEnd = phase == "End"

	if isEnd then
		local winner = match:GetAttribute("Winner")
		title.Text = if winner == "Draw" then "DRAW" elseif winner == myTeam then "VICTORY" else "DEFEAT"
		title.TextColor3 = if winner == myTeam then Color3.fromRGB(255, 225, 110) else Color3.fromRGB(255, 90, 90)
	else
		title.Text = (match:GetAttribute("StageTitle") or "COLD WARS") :: string
		title.TextColor3 = Color3.new(1, 1, 1)
	end

	-- MVP: most kills, then fewest deaths.
	local mvp: Player? = nil
	for _, p in Players:GetPlayers() do
		if not mvp or stat(p, "Kills") > stat(mvp, "Kills") or (stat(p, "Kills") == stat(mvp, "Kills") and stat(p, "Deaths") < stat(mvp, "Deaths")) then
			mvp = p
		end
	end
	subtitle.Text = if isEnd and mvp then `MVP: {mvp.DisplayName}  ({stat(mvp, "Kills")} eliminations)` else "Hold Tab to view"

	for i, team in teams do
		local col = columns[i]
		for _, child in col:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local def = TeamConfig.Teams[team]
		local list = {}
		for _, p in Players:GetPlayers() do
			if p:GetAttribute("Team") == team then
				table.insert(list, p)
			end
		end
		table.sort(list, function(a, b)
			return stat(a, "Kills") > stat(b, "Kills")
		end)
		local teamKills = match:GetAttribute(`Kills{team}`) or 0
		row(col, 0, { `{def.DisplayName}  ({teamKills})`, "K", "D", "A" }, def.Accent, true, true)
		for order, p in list do
			row(
				col,
				order,
				{ p.DisplayName, tostring(stat(p, "Kills")), tostring(stat(p, "Deaths")), tostring(stat(p, "Assists")) },
				def.Accent,
				p == player,
				p == player
			)
		end
	end
end

function ScoreboardController:Start()
	match = ReplicatedStorage:WaitForChild("Match") :: Folder
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	end)
	build()
	refreshChallenges()
	player:GetAttributeChangedSignal("Challenges"):Connect(refreshChallenges)

	ContextActionService:BindAction("ColdWarsScoreboard", function(_, state)
		held = state == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Tab, Enum.KeyCode.ButtonSelect)

	Remotes.event(Remotes.Names.Notify).OnClientEvent:Connect(function(kind: string, payload: any)
		if kind == "MatchEnd" and type(payload) == "table" then
			local delay = if payload.Cinematic then Loader.get("CinematicController").Duration + 2.5 else 3
			task.delay(delay, function()
				endScreenUntil = os.clock() + 8
			end)
		end
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		local showEnd = os.clock() < endScreenUntil and match:GetAttribute("Phase") == "End"
		local wasEnabled = gui.Enabled
		gui.Enabled = held or showEnd
		if not gui.Enabled then
			return
		end
		if not wasEnabled then
			accumulator = 1 -- refresh immediately on open
		end
		accumulator += dt
		if accumulator >= 0.25 then
			accumulator = 0
			refresh()
		end
	end)
end

return ScoreboardController
