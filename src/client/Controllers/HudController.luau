--!strict
--[[
	HudController (ModuleScript, StarterPlayerScripts.Client.Controllers.HudController)

	Match HUD (top-center strip + center banners + objective world markers),
	themed per faction: Immune = clean medical (white/blue), Pathogen =
	corrupted biological (green/magenta). Reads replicated attributes on
	ReplicatedStorage.Match (see MatchService) and listens to the Notify remote.

	Combat HUD (health, ammo, hit markers, kill feed) belongs to the weapons
	system and must stay out of the top-center strip.

	Also: team menu (M) in the lobby, using TeamService's RequestTeam.

	ScreenGui: PlayerGui.MatchHud (built here; no Studio setup needed).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TeamConfig = require(Shared.Config.TeamConfig)
local CosmeticsConfig = require(Shared.Config.CosmeticsConfig)
local GameConfig = require(Shared.Config.GameConfig)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local HudController = {
	Priority = 50,
}

type Theme = { Font: Enum.Font, Primary: Color3, Accent: Color3, Panel: Color3 }

local THEMES: { [string]: Theme } = {
	Immune = {
		Font = Enum.Font.GothamBold,
		Primary = Color3.fromRGB(235, 244, 255),
		Accent = TeamConfig.Teams.Immune.Accent,
		Panel = Color3.fromRGB(14, 24, 38),
	},
	Pathogen = {
		Font = Enum.Font.SciFi,
		Primary = Color3.fromRGB(214, 255, 190),
		Accent = TeamConfig.Teams.Pathogen.Accent,
		Panel = Color3.fromRGB(26, 10, 24),
	},
}

local gui: ScreenGui
local stageLabel: TextLabel
local timerLabel: TextLabel
local leftScore: TextLabel
local rightScore: TextLabel
local objectiveRow: Frame
local statusLabel: TextLabel
local bannerTitle: TextLabel
local bannerSubtitle: TextLabel
local teamMenu: Frame
local xpToast: TextLabel
local markers: { [Instance]: BillboardGui } = {}
local pills: { [Instance]: Frame } = {}
local match: Folder

local function theme(): Theme
	local team = player:GetAttribute("Team")
	return THEMES[team :: string] or THEMES.Immune
end

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.6
	l.Font = Enum.Font.GothamBold
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "MatchHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Top strip
	local top = Instance.new("Frame")
	top.Name = "TopStrip"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 10)
	top.Size = UDim2.fromOffset(460, 104)
	top.BackgroundTransparency = 1
	top.Parent = gui

	stageLabel = label(top, {
		Name = "Stage",
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = 13,
		Text = "",
	})
	timerLabel = label(top, {
		Name = "Timer",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromOffset(120, 34),
		TextSize = 30,
		Text = "0:00",
	})
	leftScore = label(top, {
		Name = "Left",
		Position = UDim2.new(0, 0, 0, 20),
		Size = UDim2.fromOffset(160, 28),
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	rightScore = label(top, {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 20),
		Size = UDim2.fromOffset(160, 28),
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	objectiveRow = Instance.new("Frame")
	objectiveRow.Name = "Objectives"
	objectiveRow.AnchorPoint = Vector2.new(0.5, 0)
	objectiveRow.Position = UDim2.new(0.5, 0, 0, 54)
	objectiveRow.Size = UDim2.fromOffset(400, 26)
	objectiveRow.BackgroundTransparency = 1
	objectiveRow.Parent = top
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = objectiveRow

	statusLabel = label(top, {
		Name = "Status",
		Position = UDim2.new(0, 0, 0, 84),
		Size = UDim2.new(1, 0, 0, 18),
		TextSize = 14,
		Text = "",
	})

	-- Center banner
	bannerTitle = label(gui, {
		Name = "BannerTitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(900, 60),
		TextSize = 48,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	bannerSubtitle = label(gui, {
		Name = "BannerSubtitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.3, 44),
		Size = UDim2.fromOffset(900, 30),
		TextSize = 22,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})

	-- XP toast (bottom-center, above the combat HUD's corners)
	xpToast = label(gui, {
		Name = "XpToast",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.8),
		Size = UDim2.fromOffset(400, 26),
		TextSize = 20,
		TextColor3 = Color3.fromRGB(255, 230, 120),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})

	-- Team menu (lobby only)
	teamMenu = Instance.new("Frame")
	teamMenu.Name = "TeamMenu"
	teamMenu.AnchorPoint = Vector2.new(0.5, 0.5)
	teamMenu.Position = UDim2.fromScale(0.5, 0.55)
	teamMenu.Size = UDim2.fromOffset(440, 290)
	teamMenu.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
	teamMenu.BackgroundTransparency = 0.2
	teamMenu.Visible = false
	teamMenu.Parent = gui
	Instance.new("UICorner").Parent = teamMenu
	label(
		teamMenu,
		{
			Size = UDim2.new(1, 0, 0, 36),
			Text = "CHOOSE YOUR SIDE · 15 v 15, bots fill empty seats  (M to close)",
			TextSize = 16,
		}
	)
	for i, id in TeamConfig.Order do
		local def = TeamConfig.Teams[id]
		local button = Instance.new("TextButton")
		button.Name = id
		button.Position = UDim2.new(if i == 1 then 0.04 else 0.52, 0, 0, 50)
		button.Size = UDim2.new(0.44, 0, 0, 80)
		button.BackgroundColor3 = def.Accent
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Font = Enum.Font.GothamBlack
		button.TextSize = 20
		button.Text = def.ShortName
		button.Parent = teamMenu
		Instance.new("UICorner").Parent = button
		-- seats: real players / TeamSize, the rest are bots (BotFillService)
		local seatsLabel = label(button, {
			Name = "Seats",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, 0, 0, 18),
			TextSize = 12,
			Text = "",
		})
		local function refreshSeats()
			local count = 0
			for _, other in Players:GetPlayers() do
				if other:GetAttribute("Team") == id then
					count += 1
				end
			end
			seatsLabel.Text = if TeamConfig.FillWithBots
				then `{count}/{TeamConfig.TeamSize} PLAYERS · {math.max(0, TeamConfig.TeamSize - count)} BOTS`
				else `{count} PLAYERS`
		end
		refreshSeats()
		teamMenu:GetPropertyChangedSignal("Visible"):Connect(refreshSeats)
		button.Activated:Connect(function()
			local ok, team = Remotes.func(Remotes.Names.RequestTeam):InvokeServer(id)
			refreshSeats()
			if not ok then
				button.Text = if match:GetAttribute("Phase") == "Lobby" then "TEAM FULL" else "FULL / WAIT"
				task.delay(1.2, function()
					button.Text = def.ShortName
				end)
			else
				teamMenu.Visible = false
				Loader.get("CameraController"):SetMouseUnlocked("TeamMenu", false)
			end
			local _ = team
		end)
	end

	-- Cosmetic strain picker (cycles through your faction's strains; locked ones show their level).
	local strainButton = Instance.new("TextButton")
	strainButton.Name = "Strain"
	strainButton.Position = UDim2.new(0.04, 0, 0, 142)
	strainButton.Size = UDim2.new(0.92, 0, 0, 44)
	strainButton.BackgroundColor3 = Color3.fromRGB(36, 40, 52)
	strainButton.TextColor3 = Color3.new(1, 1, 1)
	strainButton.Font = Enum.Font.GothamBold
	strainButton.TextSize = 16
	strainButton.Parent = teamMenu
	Instance.new("UICorner").Parent = strainButton
	local function strainText()
		local team = (player:GetAttribute("Team") or "Immune") :: string
		local current = (player:GetAttribute(`Strain{team}`) or "Default") :: string
		local strain = CosmeticsConfig.find(team, current)
		return `STRAIN: {if strain then string.upper(strain.Name) else current}  (click to change)`
	end
	strainButton.Text = strainText()
	player:GetAttributeChangedSignal("Team"):Connect(function()
		strainButton.Text = strainText()
	end)
	strainButton.Activated:Connect(function()
		local team = (player:GetAttribute("Team") or "Immune") :: string
		local list = CosmeticsConfig.Strains[team]
		local current = (player:GetAttribute(`Strain{team}`) or "Default") :: string
		local index = 1
		for i, strain in list do
			if strain.Id == current then
				index = i
			end
		end
		local level = (player:GetAttribute("Level") or 1) :: number
		-- Next unlocked strain; if none, show the next locked one's requirement.
		for step = 1, #list do
			local candidate = list[(index - 1 + step) % #list + 1]
			if candidate.Level <= level then
				local ok, message = Remotes.func(Remotes.Names.RequestStrain):InvokeServer(team, candidate.Id)
				strainButton.Text = if ok then strainText() else tostring(message)
				return
			end
		end
		local nextLocked = list[index % #list + 1]
		strainButton.Text = `{string.upper(nextLocked.Name)} UNLOCKS AT LEVEL {nextLocked.Level}`
		task.delay(1.5, function()
			strainButton.Text = strainText()
		end)
	end)

	-- Map vote for the next match (MatchService: VoteOptions / Votes_<stageId>).
	local voteTitle = label(teamMenu, {
		Name = "VoteTitle",
		Position = UDim2.fromOffset(0, 196),
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 14,
		Text = "",
	})
	local voteRow = Instance.new("Frame")
	voteRow.Name = "VoteRow"
	voteRow.BackgroundTransparency = 1
	voteRow.Position = UDim2.new(0.04, 0, 0, 222)
	voteRow.Size = UDim2.new(0.92, 0, 0, 52)
	voteRow.Parent = teamMenu
	local voteLayout = Instance.new("UIListLayout")
	voteLayout.FillDirection = Enum.FillDirection.Horizontal
	voteLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	voteLayout.Padding = UDim.new(0, 8)
	voteLayout.Parent = voteRow
	local myVote: string? = nil

	local function stageName(id: string): string
		for _, list in { GameConfig.Stages, GameConfig.ArenaStages } do
			for _, stage in list do
				if stage.Id == id then
					return string.upper(string.match(stage.Title, "— (.+)$") or stage.Title)
				end
			end
		end
		return string.upper(id)
	end

	local function refreshVote()
		for _, child in voteRow:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local options = string.split((match:GetAttribute("VoteOptions") or "") :: string, ",")
		local nextMode = (match:GetAttribute("NextMode") or "") :: string
		if options[1] == nil or options[1] == "" then
			voteTitle.Text = if nextMode ~= "" then `NEXT MATCH: {string.upper(nextMode)}` else ""
			return
		end
		voteTitle.Text = `NEXT MATCH: {string.upper(nextMode)} — VOTE FOR THE MAP`
		for _, id in options do
			local count = (match:GetAttribute(`Votes_{id}`) or 0) :: number
			local button = Instance.new("TextButton")
			button.Size = UDim2.new(1 / #options, -8, 1, 0)
			button.BackgroundColor3 = if myVote == id then Color3.fromRGB(90, 170, 255) else Color3.fromRGB(36, 40, 52)
			button.TextColor3 = Color3.new(1, 1, 1)
			button.Font = Enum.Font.GothamBold
			button.TextSize = 14
			button.TextWrapped = true
			button.Text = `{stageName(id)}\n{count} vote{if count == 1 then "" else "s"}`
			button.Parent = voteRow
			Instance.new("UICorner").Parent = button
			button.Activated:Connect(function()
				myVote = id
				Remotes.event(Remotes.Names.VoteMap):FireServer(id)
				refreshVote()
			end)
		end
	end
	refreshVote()
	match.AttributeChanged:Connect(function(name: string)
		if name == "VoteOptions" or name == "NextMode" or string.sub(name, 1, 6) == "Votes_" then
			if name == "VoteOptions" then
				myVote = nil
			end
			refreshVote()
		end
	end)
end

local function showBanner(title: string, subtitle: string?, color: Color3?, duration: number?)
	local t = theme()
	bannerTitle.Text = title
	bannerTitle.Font = t.Font
	bannerTitle.TextColor3 = color or t.Primary
	bannerSubtitle.Text = subtitle or ""
	bannerSubtitle.Font = t.Font
	bannerSubtitle.TextColor3 = t.Primary
	local fadeIn = TweenInfo.new(0.25)
	for _, l in { bannerTitle, bannerSubtitle } do
		TweenService:Create(l, fadeIn, { TextTransparency = 0, TextStrokeTransparency = 0.5 }):Play()
	end
	local token = {}
	bannerTitle:SetAttribute("Token", tostring(token))
	task.delay(duration or 3, function()
		if bannerTitle:GetAttribute("Token") ~= tostring(token) then
			return
		end
		for _, l in { bannerTitle, bannerSubtitle } do
			TweenService:Create(l, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local function objectiveColor(state: Instance): Color3
	if state:GetAttribute("Kind") == "Control" then
		if state:GetAttribute("Contested") then
			return Color3.fromRGB(255, 200, 40)
		end
		local owner = state:GetAttribute("Owner")
		return if owner == "Immune" or owner == "Pathogen"
			then TeamConfig.Teams[owner :: string].Accent
			else Color3.fromRGB(200, 200, 200)
	end
	local attackers = match:GetAttribute("Attackers") :: string
	local defenders = match:GetAttribute("Defenders") :: string
	if state:GetAttribute("Captured") then
		return TeamConfig.Teams[attackers].Accent
	end
	if state:GetAttribute("Contested") then
		return Color3.fromRGB(255, 200, 40)
	end
	return TeamConfig.Teams[defenders].Accent
end

local function ensurePill(state: Instance): Frame
	local pill = pills[state]
	if pill then
		return pill
	end
	local frame = Instance.new("Frame")
	frame.Name = state.Name
	frame.LayoutOrder = (state:GetAttribute("Order") or 0) :: number
	frame.Size = UDim2.fromOffset(56, 24)
	frame.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
	frame.BackgroundTransparency = 0.25
	frame.Parent = objectiveRow
	Instance.new("UICorner").Parent = frame
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.Parent = frame
	Instance.new("UICorner").Parent = fill
	label(frame, {
		Name = "Letter",
		Size = UDim2.fromScale(1, 1),
		TextSize = 16,
		Text = state:GetAttribute("Id") or "?",
		ZIndex = 2,
	})
	pills[state] = frame
	return frame
end

local function ensureMarker(state: Instance): BillboardGui
	local marker = markers[state]
	if marker then
		return marker
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = `Objective_{state.Name}`
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(60, 46)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 2000
	label(
		billboard,
		{ Name = "Letter", Size = UDim2.new(1, 0, 0, 28), TextSize = 24, Text = state:GetAttribute("Id") or "?" }
	)
	label(
		billboard,
		{ Name = "Distance", Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 16), TextSize = 12 }
	)
	-- Client-only invisible anchor part the billboard sits on.
	local anchor = Instance.new("Part")
	anchor.Name = "ObjectiveMarkerAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Parent = workspace.CurrentCamera
	billboard.Adornee = anchor
	billboard.Destroying:Connect(function()
		anchor:Destroy()
	end)
	billboard.Parent = gui
	markers[state] = billboard
	return billboard
end

local function clearObjectiveUi(alive: { [Instance]: boolean })
	for state, pill in pills do
		if not alive[state] then
			pill:Destroy()
			pills[state] = nil
		end
	end
	for state, marker in markers do
		if not alive[state] then
			marker:Destroy()
			markers[state] = nil
		end
	end
end

local function update()
	local t = theme()
	local phase = match:GetAttribute("Phase") :: string
	local endsAt = match:GetAttribute("PhaseEndsAt") :: number
	local remaining = if endsAt and endsAt > 0 then endsAt - workspace:GetServerTimeNow() else 0

	stageLabel.Font = t.Font
	stageLabel.TextColor3 = t.Accent
	local stageTitle = (match:GetAttribute("StageTitle") or "") :: string
	-- Invasion route: NOSE ▸ NOSTRIL ▸ LUNGS with the current stage highlighted.
	local stageIndex = (match:GetAttribute("StageIndex") or 0) :: number
	if match:GetAttribute("Mode") == "Invasion" and stageIndex > 0 then
		local parts = {}
		for i, stage in GameConfig.Stages do
			local name = string.upper(stage.Id)
			if i < stageIndex then
				table.insert(parts, `<font transparency="0.55"><s>{name}</s></font>`)
			elseif i == stageIndex then
				table.insert(parts, `<b>{name}</b>`)
			else
				table.insert(parts, `<font transparency="0.4">{name}</font>`)
			end
		end
		stageLabel.RichText = true
		stageLabel.Text = `{stageTitle}   ·   {table.concat(parts, " ▸ ")}`
	else
		stageLabel.RichText = false
		stageLabel.Text = stageTitle
	end
	timerLabel.Font = t.Font
	timerLabel.TextColor3 = if remaining < 30 and phase == "Stage" then Color3.fromRGB(255, 90, 90) else t.Primary

	if phase == "Lobby" then
		timerLabel.Text = if match:GetAttribute("WaitingForPlayers") then "--:--" else formatTime(remaining)
	else
		timerLabel.Text = formatTime(remaining)
	end

	local myTeam = (player:GetAttribute("Team") or "Immune") :: string
	local enemyTeam = TeamConfig.opposite(myTeam :: any)
	leftScore.Font = t.Font
	rightScore.Font = t.Font
	leftScore.TextColor3 = TeamConfig.Teams[myTeam].Accent
	rightScore.TextColor3 = TeamConfig.Teams[enemyTeam].Accent
	local mode = match:GetAttribute("Mode")
	if mode == "Survival" and phase ~= "Lobby" then
		local wave = match:GetAttribute("Wave") or 0
		local waves = match:GetAttribute("WaveCount") or 0
		local vitality = (match:GetAttribute("HostVitality") or 0) :: number
		local vitalityMax = math.max((match:GetAttribute("HostVitalityMax") or 1) :: number, 1)
		timerLabel.Text = `WAVE {wave}/{waves}`
		timerLabel.TextColor3 = t.Primary
		leftScore.Text = `HOST {math.floor(vitality / vitalityMax * 100)}%`
		leftScore.TextColor3 = if vitality / vitalityMax < 0.3
			then Color3.fromRGB(255, 90, 90)
			else TeamConfig.Teams.Immune.Accent
		rightScore.Text = `{match:GetAttribute("BotsRemaining") or 0} PATHOGENS`
		rightScore.TextColor3 = TeamConfig.Teams.Pathogen.Accent
	end
	local scoreKey = if mode == "Domination" then "Score" else "Kills"
	local target = match:GetAttribute("ScoreTarget")
	local suffix = if (mode == "Domination" or mode == "Elimination")
			and type(target) == "number"
			and target > 0
		then `/{target}`
		else ""
	if mode ~= "Survival" or phase == "Lobby" then
		leftScore.Text = `{TeamConfig.Teams[myTeam].ShortName}  {match:GetAttribute(`{scoreKey}{myTeam}`) or 0}{suffix}`
		rightScore.Text =
			`{match:GetAttribute(`{scoreKey}{enemyTeam}`) or 0}{suffix}  {TeamConfig.Teams[enemyTeam].ShortName}`
	end

	-- Objectives
	local folder = match:FindFirstChild("Objectives")
	local alive: { [Instance]: boolean } = {}
	local statusText = ""
	local camera = workspace.CurrentCamera
	if folder then
		for _, state in folder:GetChildren() do
			alive[state] = true
			local pill = ensurePill(state)
			local fill = pill:FindFirstChild("Fill") :: Frame
			local progress = (state:GetAttribute("Progress") or 0) :: number
			local color = objectiveColor(state)
			local active = state:GetAttribute("Active") == true
			if state:GetAttribute("Kind") == "Control" then
				-- Progress is -1 (Immune) .. +1 (Pathogen).
				local side = if progress >= 0 then "Pathogen" else "Immune"
				fill.BackgroundColor3 = TeamConfig.Teams[side].Accent
				fill.Size = UDim2.fromScale(math.abs(progress), 1)
			else
				fill.BackgroundColor3 = TeamConfig.Teams[match:GetAttribute("Attackers") :: string].Accent
				fill.Size = UDim2.fromScale(progress, 1)
			end
			pill.BackgroundColor3 = if active then color:Lerp(Color3.new(0, 0, 0), 0.6) else Color3.fromRGB(20, 20, 26)
			local stroke = pill:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
			stroke.Color = color
			stroke.Thickness = if active then 2 else 1
			stroke.Parent = pill

			local marker = ensureMarker(state)
			marker.Enabled = active
			local position = state:GetAttribute("Position") :: Vector3
			if position then
				local anchor = marker.Adornee :: any
				if anchor then
					anchor.CFrame = CFrame.new(position + Vector3.new(0, 18, 0))
				end
				local distance = (camera.CFrame.Position - position).Magnitude
				local distanceLabel = marker:FindFirstChild("Distance") :: TextLabel
				distanceLabel.Text = `{math.floor(distance)}m`
				local letter = marker:FindFirstChild("Letter") :: TextLabel
				letter.TextColor3 = color
			end

			if state:GetAttribute("Kind") == "Control" then
				-- Domination: report the point you're standing on, if any.
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local radius = (state:GetAttribute("Radius") or 0) :: number
				if root and position then
					local offset = root.Position - position
					if Vector3.new(offset.X, 0, offset.Z).Magnitude <= radius then
						local owner = state:GetAttribute("Owner")
						local name = string.upper((state:GetAttribute("Name") or "") :: string)
						statusText = if state:GetAttribute("Contested")
							then `{name} — CONTESTED`
							elseif owner == myTeam then `{name} — SECURED`
							else `CAPTURING {name} — {math.floor(math.abs(progress) * 100)}%`
					end
				end
			elseif active then
				local name = (state:GetAttribute("Name") or "") :: string
				local attacking = myTeam == match:GetAttribute("Attackers")
				if state:GetAttribute("Kind") == "Core" then
					local health = (state:GetAttribute("Health") or 0) :: number
					local maxHealth = (state:GetAttribute("MaxHealth") or 1) :: number
					statusText = `{if attacking then "DESTROY" else "PROTECT"} {string.upper(name)} — {math.ceil(
						health / maxHealth * 100
					)}%`
				elseif state:GetAttribute("Contested") then
					statusText = `{string.upper(name)} — CONTESTED`
				else
					statusText = `{if attacking then "CAPTURE" else "DEFEND"} {string.upper(name)} — {math.floor(
						progress * 100
					)}%`
				end
			end
		end
	end
	clearObjectiveUi(alive)

	if phase == "Lobby" then
		statusText = if match:GetAttribute("WaitingForPlayers")
			then "WAITING FOR PLAYERS"
			elseif
				(match:GetAttribute("VoteOptions") or "") ~= ""
			then "MATCH STARTING — press M to pick a side and vote for the map"
			else "MATCH STARTING — press M to pick a side"
	elseif phase == "StageIntro" then
		statusText = (match:GetAttribute("StageSubtitle") or "") :: string
	elseif phase == "Stage" and mode == "Survival" then
		statusText = "DEFEND THE HOST — keep pathogens out of the core zone"
	elseif phase == "StageTransition" then
		statusText = "THE INFECTION SPREADS DEEPER…"
	end
	statusLabel.Font = t.Font
	statusLabel.TextColor3 = t.Primary
	statusLabel.Text = statusText

	if match:GetAttribute("TeamSwitch") ~= true and phase ~= "Lobby" and teamMenu.Visible then
		teamMenu.Visible = false
		Loader.get("CameraController"):SetMouseUnlocked("TeamMenu", false)
	end
end

local xpTotal = 0
local xpToken = 0
local function showXp(payload: any)
	xpTotal += tonumber(payload.Amount) or 0
	xpToken += 1
	local token = xpToken
	xpToast.Text = if payload.LeveledUp
		then `LEVEL UP!  LEVEL {payload.Level}`
		else `+{xpTotal} XP  {string.upper(tostring(payload.Reason or ""))}`
	xpToast.TextTransparency = 0
	xpToast.TextStrokeTransparency = 0.5
	task.delay(2.2, function()
		if token == xpToken then
			xpTotal = 0
			TweenService:Create(xpToast, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 })
				:Play()
		end
	end)
end

local function onNotify(kind: string, payload: any)
	if type(payload) ~= "table" then
		return
	end
	local sounds = Loader.get("SoundController")
	if kind == "XP" then
		showXp(payload)
		sounds:Play(if payload.LeveledUp then "LevelUp" else "XpGain")
		return
	end
	local myTeam = player:GetAttribute("Team")
	local attacking = myTeam == match:GetAttribute("Attackers")
	if kind == "StageStart" then
		sounds:Play("StageStart")
		showBanner(payload.Title or "", payload.Subtitle, nil, 4)
	elseif kind == "ObjectiveCaptured" and payload.Kind == "Wave" then
		sounds:Play("WaveCleared")
		showBanner(
			string.upper(payload.Name or "WAVE CLEARED"),
			"Resupply and regroup",
			Color3.fromRGB(140, 255, 140),
			3
		)
	elseif kind == "ObjectiveCaptured" then
		local verb = if payload.Kind == "Core" then "DESTROYED" else "CAPTURED"
		sounds:Play(if attacking then "ObjectiveCaptured" else "ObjectiveLost")
		showBanner(
			`{string.upper(payload.Name or "OBJECTIVE")} {verb}`,
			if attacking then "Push forward!" else "Fall back and regroup!",
			if attacking then Color3.fromRGB(140, 255, 140) else Color3.fromRGB(255, 120, 120),
			3
		)
	elseif kind == "StageWon" then
		showBanner(if attacking then "BREACH SUCCESSFUL" else "DEFENSES BREACHED", "Moving to the next stage", nil, 4)
	elseif kind == "Banner" then
		-- generic banner (used by the Infection mode): { Title, Subtitle?, Color?, Duration? }
		showBanner(
			tostring(payload.Title or ""),
			payload.Subtitle,
			if typeof(payload.Color) == "Color3" then payload.Color else nil,
			if type(payload.Duration) == "number" then payload.Duration else 3
		)
	elseif kind == "MatchEnd" then
		local won = payload.Winner == myTeam
		if payload.Cinematic then
			-- Let the host-defeat cinematic play first.
			local cinematic = Loader.get("CinematicController")
			task.wait(cinematic.Duration - 0.6)
		end
		sounds:Play(if won then "Victory" else "Defeat")
		showBanner(
			if payload.Winner == "Draw" then "DRAW" elseif won then "VICTORY" else "DEFEAT",
			payload.Reason,
			if won then Color3.fromRGB(255, 230, 120) else Color3.fromRGB(255, 80, 80),
			8
		)
	end
end

function HudController:Start()
	match = ReplicatedStorage:WaitForChild("Match") :: Folder
	build()
	Remotes.event(Remotes.Names.Notify).OnClientEvent:Connect(onNotify)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or input.KeyCode ~= Enum.KeyCode.M then
			return
		end
		if match:GetAttribute("Phase") ~= "Lobby" and match:GetAttribute("TeamSwitch") ~= true then
			return
		end
		teamMenu.Visible = not teamMenu.Visible
		Loader.get("CameraController"):SetMouseUnlocked("TeamMenu", teamMenu.Visible)
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.1 then
			accumulator = 0
			update()
		end
	end)
end

return HudController
