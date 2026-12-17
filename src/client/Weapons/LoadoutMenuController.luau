--!strict
--[[
	LoadoutMenuController (ModuleScript, StarterPlayerScripts.Client.Weapons.LoadoutMenuController)
	Auto-loaded. Class selection menu (key B / gamepad D-pad up / tap the CLASS chip). Shows
	one card per class of the local player's faction (Shared/Weapons/Loadouts.Classes),
	ordered and headed by its role (Loadouts.Roles: Assault, Tank, Medic, Recon/Sniper, Engineer,
	Flanker, Specialist, Demolition), with its primary, secondary, grenade and ability. Classes
	with Loadouts.PrimaryOptions (Tank: shotgun/LMG, Recon: sniper/marksman) show a chip per
	primary; RequestLoadout(className, primary?) is validated by the server.
	An always-visible CLASS chip (bottom left, above the health panel) shows the current role
	and class and how to change it; it pulses while you are dead so you can switch before
	respawning. Hidden during the title screen and cinematics. Picking a card calls RequestLoadout; the server
	validates and applies it immediately while spawn-protected, otherwise on next spawn.
	Unlocks the mouse through CameraController:SetMouseUnlocked while open.
	The ARMORY button switches to weapon finishes (Shared/Weapons/WeaponSkins): one row per
	faction weapon with its kill count and a chip per finish; picking one calls
	RequestWeaponSkin.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local Loadouts = require(Shared.Weapons.Loadouts)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local Abilities = require(Shared.Weapons.Abilities)
local Unlocks = require(Shared.Weapons.Unlocks)
local WeaponSkins = require(Shared.Weapons.WeaponSkins)
local Achievements = require(Shared.Weapons.Achievements)

local localPlayer = Players.LocalPlayer

local LoadoutMenuController = { Priority = 80 }

local gui: ScreenGui? = nil
local status: TextLabel? = nil
local requestRemote: RemoteFunction
local skinRemote: RemoteFunction
local careerRemote: RemoteFunction
local open: () -> ()

local THEME = {
	Immune = {
		accent = Color3.fromRGB(60, 160, 255),
		panel = Color3.fromRGB(12, 22, 36),
		text = Color3.fromRGB(235, 242, 250),
	},
	Pathogen = {
		accent = Color3.fromRGB(220, 70, 200),
		panel = Color3.fromRGB(22, 14, 26),
		text = Color3.fromRGB(205, 255, 150),
	},
}

local function setMouse(unlocked: boolean)
	local ok, camera = pcall(Loader.get, "CameraController")
	if ok and camera and camera.SetMouseUnlocked then
		camera:SetMouseUnlocked("LoadoutMenu", unlocked)
	end
end

local function close()
	if gui then
		gui:Destroy()
		gui = nil
		status = nil
	end
	setMouse(false)
end

local function nameOf(id: string): string
	local def = WeaponRegistry.get(id)
	if def then
		return def.displayName
	end
	local ability = Abilities[id]
	return if ability then ability.displayName else id
end

local function textLabel(
	parent: Instance,
	text: string,
	size: number,
	color: Color3,
	y: number,
	height: number,
	bold: boolean?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Font = if bold then Enum.Font.GothamBlack else Enum.Font.Gotham
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Position = UDim2.fromOffset(12, y)
	l.Size = UDim2.new(1, -24, 0, height)
	l.Parent = parent
	return l
end

local function screenFor(theme: any, titleText: string, hintText: string): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = "LoadoutMenu"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 20
	screen.Parent = localPlayer:WaitForChild("PlayerGui")
	gui = screen

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.Parent = screen

	local title = textLabel(screen, titleText, 28, theme.text, 0, 40, true)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0.12, 0)
	title.Size = UDim2.fromOffset(900, 40)
	title.TextXAlignment = Enum.TextXAlignment.Center

	local hint = textLabel(screen, hintText, 14, theme.text, 0, 20)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0.12, 44)
	hint.Size = UDim2.fromOffset(900, 20)
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextTransparency = 0.3
	status = hint
	return screen
end

local function switchButton(screen: ScreenGui, theme: any, text: string, onClick: () -> (), xOffset: number?)
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, xOffset or 0, 0.95, 0)
	button.Size = UDim2.fromOffset(240, 36)
	button.BackgroundColor3 = theme.panel
	button.TextColor3 = theme.accent
	button.Font = Enum.Font.GothamBlack
	button.TextSize = 16
	button.Text = text
	button.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = theme.accent
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	button.Activated:Connect(onClick)
end

local function openArmory()
	close()
	local faction = localPlayer:GetAttribute("Team")
	if type(faction) ~= "string" or not Loadouts.Classes[faction] then
		return
	end
	local theme = THEME[faction] or THEME.Immune
	local screen = screenFor(
		theme,
		"ARMORY · WEAPON FINISHES",
		"Cosmetic only. Faction finishes unlock by level, mastery finishes by kills with that weapon.  [B] close"
	)

	local list = Instance.new("ScrollingFrame")
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.Position = UDim2.new(0.5, 0, 0.12, 80)
	list.Size = UDim2.new(0, 960, 0.7, -80)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local skins = WeaponSkins.list(faction)
	for index, def in WeaponRegistry.forFaction(faction) do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -12, 0, 64)
		row.BackgroundColor3 = theme.panel
		row.BackgroundTransparency = 0.1
		row.Parent = list
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = row

		local kills = localPlayer:GetAttribute(WeaponSkins.killsAttribute(def.id))
		local name = textLabel(row, string.upper(def.displayName), 16, theme.accent, 8, 20, true)
		name.Size = UDim2.fromOffset(250, 20)
		local sub = textLabel(row, `{if type(kills) == "number" then kills else 0} kills`, 12, theme.text, 32, 16)
		sub.Size = UDim2.fromOffset(250, 16)

		local equipped = localPlayer:GetAttribute(WeaponSkins.attribute(def.id))
		local current = if type(equipped) == "string" then equipped else WeaponSkins.DefaultId
		for i, skin in skins do
			local v = WeaponSkins.visual(def, skin.Id)
			local unlocked = WeaponSkins.isUnlockedFor(localPlayer, def.id, skin)
			local chip = Instance.new("TextButton")
			chip.Position = UDim2.fromOffset(270 + (i - 1) * 66, 8)
			chip.Size = UDim2.fromOffset(60, 48)
			chip.BackgroundColor3 = v.body
			chip.AutoButtonColor = unlocked
			chip.Text = ""
			chip.Parent = row
			local chipCorner = Instance.new("UICorner")
			chipCorner.CornerRadius = UDim.new(0, 6)
			chipCorner.Parent = chip
			local stroke = Instance.new("UIStroke")
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = if skin.Id == current then Color3.new(1, 1, 1) else v.glow
			stroke.Thickness = if skin.Id == current then 3 else 1
			stroke.Parent = chip
			local stripe = Instance.new("Frame")
			stripe.BorderSizePixel = 0
			stripe.BackgroundColor3 = v.accent
			stripe.Position = UDim2.new(0, 4, 1, -14)
			stripe.Size = UDim2.new(1, -8, 0, 4)
			stripe.Parent = chip
			local glow = Instance.new("Frame")
			glow.BorderSizePixel = 0
			glow.BackgroundColor3 = v.glow
			glow.Position = UDim2.new(0, 4, 1, -8)
			glow.Size = UDim2.new(1, -8, 0, 4)
			glow.Parent = chip
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.new(1, -4, 0, 30)
			label.Position = UDim2.fromOffset(2, 2)
			label.TextWrapped = true
			label.TextScaled = true
			label.Font = Enum.Font.GothamBold
			local _, _, brightness = v.body:ToHSV()
			label.TextColor3 = if brightness > 0.6 then Color3.new(0.08, 0.08, 0.1) else Color3.new(1, 1, 1)
			label.Text = if unlocked then skin.Name else `🔒 {WeaponSkins.requirement(skin)}`
			label.Parent = chip
			if not unlocked then
				chip.BackgroundTransparency = 0.55
			end
			chip.Activated:Connect(function()
				if not unlocked then
					if status then
						status.Text = `{skin.Name}: unlocks at {WeaponSkins.requirement(skin)}`
					end
					return
				end
				local ok, success, message = pcall(function()
					return skinRemote:InvokeServer(def.id, skin.Id)
				end)
				if status then
					status.Text = if ok then `{def.displayName}: {message}` else "Network error"
				end
				if ok and success then
					openArmory() -- redraw with the new selection
				end
			end)
		end
	end
	switchButton(screen, theme, "◂ CLASSES", function()
		open()
	end)
	setMouse(true)
end

local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function progressBar(parent: Instance, theme: any, fraction: number, y: number)
	local track = Instance.new("Frame")
	track.Position = UDim2.new(0, 12, 0, y)
	track.Size = UDim2.new(1, -24, 0, 6)
	track.BackgroundColor3 = Color3.new(0, 0, 0)
	track.BackgroundTransparency = 0.5
	track.BorderSizePixel = 0
	track.Parent = parent
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	fill.BackgroundColor3 = theme.accent
	fill.BorderSizePixel = 0
	fill.Parent = track
end

local function openCareer()
	close()
	local faction = localPlayer:GetAttribute("Team")
	local theme = THEME[if type(faction) == "string" then faction else "Immune"] or THEME.Immune
	local screen = screenFor(
		theme,
		"CAREER · STATS & ACHIEVEMENTS",
		"Lifetime record. Daily challenges are on the scoreboard (Tab).  [B] close"
	)
	switchButton(screen, theme, "◂ CLASSES", function()
		open()
	end)
	setMouse(true)

	local ok, data = pcall(function()
		return careerRemote:InvokeServer()
	end)
	if gui ~= screen then
		return -- closed while waiting
	end
	if not ok or type(data) ~= "table" then
		if status then
			status.Text = "Career data unavailable (profile still loading?)"
		end
		return
	end
	local stats = data.stats or {}
	local counters = data.counters or {}
	local unlocked = data.achievements or {}

	-- Left column: lifetime stats + top weapons.
	local left = Instance.new("ScrollingFrame")
	left.AnchorPoint = Vector2.new(0.5, 0)
	left.Position = UDim2.new(0.5, -250, 0.12, 80)
	left.Size = UDim2.new(0, 440, 0.7, -80)
	left.BackgroundColor3 = theme.panel
	left.BackgroundTransparency = 0.1
	left.BorderSizePixel = 0
	left.ScrollBarThickness = 6
	left.AutomaticCanvasSize = Enum.AutomaticSize.Y
	left.CanvasSize = UDim2.new()
	left.Parent = screen
	local kills = stats.Kills or 0
	local deaths = stats.Deaths or 0
	local wins = stats.Wins or 0
	local matches = stats.Matches or 0
	local rows = {
		{ "Level", formatNumber(stats.Level or 1) },
		{ "Eliminations", formatNumber(kills) },
		{ "Deaths", formatNumber(deaths) },
		{ "K/D", string.format("%.2f", kills / math.max(1, deaths)) },
		{ "Assists", formatNumber(stats.Assists or 0) },
		{ "Headshot eliminations", formatNumber(counters.Headshots or 0) },
		{ "Damage dealt", formatNumber(counters.DamageDealt or 0) },
		{ "Ultimates used", formatNumber(counters.UltimatesUsed or 0) },
		{ "Matches", formatNumber(matches) },
		{ "Wins", `{formatNumber(wins)} ({math.floor(wins / math.max(1, matches) * 100 + 0.5)}%)` },
		{ "Objectives", formatNumber(stats.ObjectivesCaptured or 0) },
	}
	local y = 8
	textLabel(left, "LIFETIME", 16, theme.accent, y, 20, true)
	y += 26
	for _, row in rows do
		textLabel(left, row[1], 14, theme.text, y, 18)
		local value = textLabel(left, row[2], 14, theme.text, y, 18, true)
		value.TextXAlignment = Enum.TextXAlignment.Right
		y += 22
	end
	y += 10
	textLabel(left, "TOP WEAPONS", 16, theme.accent, y, 20, true)
	y += 26
	local weapons = {}
	for id, s in data.weapons or {} do
		if type(s) == "table" and type(s.K) == "number" and s.K > 0 then
			table.insert(weapons, { id = id, k = s.K, h = if type(s.H) == "number" then s.H else 0 })
		end
	end
	table.sort(weapons, function(a, b)
		return a.k > b.k
	end)
	if #weapons == 0 then
		textLabel(left, "No eliminations yet.", 14, theme.text, y, 18)
		y += 22
	end
	for i = 1, math.min(8, #weapons) do
		local w = weapons[i]
		local def = WeaponRegistry.get(w.id)
		textLabel(left, if def then def.displayName else w.id, 14, theme.text, y, 18)
		local value = textLabel(
			left,
			`{formatNumber(w.k)} K · {math.floor(w.h / math.max(1, w.k) * 100 + 0.5)}% HS`,
			14,
			theme.text,
			y,
			18,
			true
		)
		value.TextXAlignment = Enum.TextXAlignment.Right
		y += 22
	end

	-- Right column: achievements.
	local right = Instance.new("ScrollingFrame")
	right.AnchorPoint = Vector2.new(0.5, 0)
	right.Position = UDim2.new(0.5, 230, 0.12, 80)
	right.Size = UDim2.new(0, 500, 0.7, -80)
	right.BackgroundTransparency = 1
	right.BorderSizePixel = 0
	right.ScrollBarThickness = 6
	right.AutomaticCanvasSize = Enum.AutomaticSize.Y
	right.CanvasSize = UDim2.new()
	right.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = right
	local done = 0
	for index, a in Achievements.List do
		local value = counters[a.Counter] or 0
		local isDone = unlocked[a.Id] ~= nil
		if isDone then
			done += 1
		end
		local card = Instance.new("Frame")
		card.LayoutOrder = if isDone then index + 1000 else index
		card.Size = UDim2.new(1, -12, 0, 58)
		card.BackgroundColor3 = theme.panel
		card.BackgroundTransparency = if isDone then 0.35 else 0.1
		card.Parent = right
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card
		textLabel(card, `{if isDone then "✓ " else ""}{string.upper(a.Name)}`, 14, theme.accent, 6, 18, true)
		local xp = textLabel(card, `+{a.Xp} XP`, 12, theme.text, 6, 18, true)
		xp.TextXAlignment = Enum.TextXAlignment.Right
		textLabel(
			card,
			`{a.Description} · {formatNumber(math.min(value, a.Target))}/{formatNumber(a.Target)}`,
			12,
			theme.text,
			24,
			16
		)
		progressBar(card, theme, if isDone then 1 else value / a.Target, 44)
	end
	if status then
		status.Text =
			`{done}/{#Achievements.List} achievements · Daily challenges are on the scoreboard (Tab).  [B] close`
	end
end

function open()
	close()
	local faction = localPlayer:GetAttribute("Team")
	if type(faction) ~= "string" or not Loadouts.Classes[faction] then
		return
	end
	local theme = THEME[faction] or THEME.Immune
	local screen = screenFor(
		theme,
		`{string.upper(faction)} CLASSES`,
		"Pick a class (Tank and Recon: pick a primary too). Applies now if you just spawned, else on respawn.  [B] close"
	)

	local grid = Instance.new("Frame")
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.Position = UDim2.new(0.5, 0, 0.12, 80)
	grid.Size = UDim2.fromOffset(960, 420)
	grid.BackgroundTransparency = 1
	grid.Parent = screen
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(228, 196)
	layout.CellPadding = UDim2.fromOffset(12, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = grid

	local current = localPlayer:GetAttribute("Class")
	local currentPrimary = localPlayer:GetAttribute("ClassPrimary")

	local function choose(className: string, primary: string?)
		local ok, success, message = pcall(function()
			return requestRemote:InvokeServer(className, primary)
		end)
		local role = Loadouts.RoleTitles[Loadouts.ClassRoles[className] or ""] or className
		if status then
			status.Text = if ok and success
				then `{role} ({className}{if primary then ", " .. nameOf(primary) else ""}): {message}`
				else `Could not select {className}: {if ok then message else "network error"}`
		end
		if ok and success then
			task.delay(0.6, close)
		end
	end

	for order, className in Loadouts.classesByRole(faction) do
		local loadout = Loadouts.Classes[faction][className]
		local options = Loadouts.primaryOptions(faction, className)
		local isCurrent = current == className
		-- the primary this card shows: the one you picked last time, else the class default
		local shownPrimary = if isCurrent
				and type(currentPrimary) == "string"
				and table.find(options, currentPrimary)
			then currentPrimary
			else loadout.Primary
		local unlocked = Unlocks.isUnlocked(localPlayer, faction, className)

		local card = Instance.new("TextButton")
		card.Name = className
		card.LayoutOrder = order
		card.Text = ""
		card.AutoButtonColor = unlocked
		card.BackgroundColor3 = theme.panel
		card.BackgroundTransparency = if unlocked then 0.1 else 0.5
		card.Parent = grid
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card
		local stroke = Instance.new("UIStroke")
		stroke.Color = theme.accent
		stroke.Thickness = if isCurrent then 3 else 1
		stroke.Transparency = if isCurrent then 0 else 0.6
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = card

		local roleId = Loadouts.ClassRoles[className] or ""
		local title = textLabel(card, Loadouts.RoleTitles[roleId] or "CLASS", 15, theme.accent, 8, 20, true)
		title.TextScaled = false
		local nameLabel =
			textLabel(card, className .. (if isCurrent then "  · EQUIPPED" else ""), 13, theme.text, 30, 16, true)
		nameLabel.TextTransparency = 0.15
		if not unlocked then
			local lock = textLabel(
				card,
				`LOCKED · LV {Unlocks.requiredLevel(faction, className)}`,
				12,
				Color3.fromRGB(255, 200, 80),
				30,
				16,
				true
			)
			lock.TextXAlignment = Enum.TextXAlignment.Right
		end
		textLabel(card, Loadouts.ClassBlurbs[className] or "", 12, theme.text, 48, 30)
		textLabel(card, "▸ " .. nameOf(shownPrimary), 13, theme.text, 82, 18, true)
		textLabel(card, "▸ " .. nameOf(loadout.Secondary), 12, theme.text, 102, 16)
		textLabel(card, "▸ " .. nameOf(loadout.Grenade), 12, theme.text, 120, 16)
		textLabel(card, "◆ " .. nameOf(loadout.Ability), 12, theme.accent, 138, 16, true)

		-- primary choice chips (Tank: shotgun / machine gun, Recon: sniper / marksman)
		if #options > 1 then
			local row = Instance.new("Frame")
			row.BackgroundTransparency = 1
			row.Position = UDim2.fromOffset(12, 162)
			row.Size = UDim2.new(1, -24, 0, 24)
			row.Parent = card
			local rowLayout = Instance.new("UIListLayout")
			rowLayout.FillDirection = Enum.FillDirection.Horizontal
			rowLayout.Padding = UDim.new(0, 6)
			rowLayout.Parent = row
			for _, option in options do
				local def = WeaponRegistry.get(option)
				local chip = Instance.new("TextButton")
				chip.Name = option
				chip.Size = UDim2.new(1 / #options, -6 * (#options - 1) / #options, 1, 0)
				chip.Text = Loadouts.OptionLabels[option] or string.upper(if def then def.category else option)
				chip.Font = Enum.Font.GothamBold
				chip.TextSize = 11
				chip.TextColor3 = if option == shownPrimary then theme.panel else theme.text
				chip.BackgroundColor3 = theme.accent
				chip.BackgroundTransparency = if option == shownPrimary then 0 else 0.75
				chip.AutoButtonColor = unlocked
				chip.Parent = row
				local chipCorner = Instance.new("UICorner")
				chipCorner.CornerRadius = UDim.new(0, 5)
				chipCorner.Parent = chip
				chip.Activated:Connect(function()
					choose(className, option)
				end)
			end
		end

		card.Activated:Connect(function()
			choose(className, if #options > 1 then shownPrimary else nil)
		end)
	end
	switchButton(screen, theme, "ARMORY ▸", openArmory, -130)
	switchButton(screen, theme, "CAREER ▸", openCareer, 130)
	setMouse(true)
end

local function defaultClass(faction: string): string?
	local default = Loadouts.Default[faction]
	for className, loadout in Loadouts.Classes[faction] or {} do
		if default and loadout.Primary == default.Primary then
			return className
		end
	end
	return nil
end

local function isPlaying(name: string, method: string): boolean
	local ok, controller = pcall(Loader.get, name)
	if not ok or not controller or not controller[method] then
		return false
	end
	local okCall, result = pcall(controller[method], controller)
	return okCall and result == true
end

local function isTouch(): boolean
	local ok, touch = pcall(Loader.get, "TouchControlsController")
	if ok and touch and touch.IsTouch then
		local okCall, result = pcall(touch.IsTouch, touch)
		return okCall and result == true
	end
	return false
end

local function isDead(): boolean
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid == nil or humanoid.Health <= 0
end

-- Small always-on HUD chip: current role/class + how to open the menu.
local function runChip()
	local screen = Instance.new("ScreenGui")
	screen.Name = "ClassChip"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 5
	screen.Parent = localPlayer:WaitForChild("PlayerGui")

	local chip = Instance.new("TextButton")
	chip.Name = "Chip"
	chip.AnchorPoint = Vector2.new(0, 1)
	chip.Position = UDim2.new(0, 24, 1, -108)
	chip.Size = UDim2.fromOffset(0, 26)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.AutoButtonColor = true
	chip.Font = Enum.Font.GothamBold
	chip.TextSize = 13
	chip.TextXAlignment = Enum.TextXAlignment.Left
	chip.BackgroundTransparency = 0.35
	chip.Visible = false
	chip.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = chip
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = chip
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = chip

	chip.Activated:Connect(function()
		if not gui then
			open()
		end
	end)

	while screen.Parent do
		local faction = localPlayer:GetAttribute("Team")
		local hidden = type(faction) ~= "string"
			or not Loadouts.Classes[faction]
			or gui ~= nil
			or isPlaying("TitleController", "IsActive")
			or isPlaying("CinematicController", "IsPlaying")
			or isPlaying("TransitionController", "IsPlaying")
		chip.Visible = not hidden
		if not hidden then
			local theme = THEME[faction] or THEME.Immune
			local className = localPlayer:GetAttribute("Class")
			if type(className) ~= "string" then
				className = defaultClass(faction) or "Default"
			end
			local role = Loadouts.RoleTitles[Loadouts.ClassRoles[className] or ""] or "CLASS"
			local key = if isTouch() then "TAP" else "[B]"
			local dead = isDead()
			chip.Text = if dead
				then `{key} CHANGE CLASS BEFORE RESPAWN · {role}`
				else `{role} · {className}    {key} CHANGE CLASS`
			chip.TextColor3 = theme.text
			chip.BackgroundColor3 = theme.panel
			stroke.Color = theme.accent
			local pulse = if dead then 0.5 + 0.5 * math.sin(os.clock() * 6) else 0
			stroke.Thickness = 1 + pulse * 2
			stroke.Transparency = if dead then 0 else 0.5
		end
		task.wait(if chip.Visible and isDead() then 0.05 else 0.25)
	end
end

function LoadoutMenuController:Start()
	requestRemote = Remotes.func(Remotes.Names.RequestLoadout)
	skinRemote = Remotes.func(Remotes.Names.RequestWeaponSkin)
	careerRemote = Remotes.func(Remotes.Names.GetCareer)
	ContextActionService:BindAction("CW_LoadoutMenu", function(_, state)
		if state == Enum.UserInputState.Begin then
			if gui then
				close()
			else
				open()
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.B, Enum.KeyCode.DPadUp)
	localPlayer:GetAttributeChangedSignal("Team"):Connect(close)
	task.spawn(runChip)
end

return LoadoutMenuController
