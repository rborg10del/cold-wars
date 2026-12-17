--!strict
--[[
	CombatHudController (ModuleScript, StarterPlayerScripts.Client.Weapons.CombatHudController)
	Auto-loaded. ScreenGui "CombatHud": everything combat-related on screen. Built in code,
	no image assets. Layout keeps the top-center strip free for the match HUD (MatchHud).

	  bottom-left    health bar + active status chips
	  bottom-right   weapon name, magazine / reserve, fire mode, reload bar, grenade count,
	                 ability cooldown
	  center         dynamic crosshair (gap follows real spread), hit marker (white body,
	                 red headshot/kill), charge ring, scope overlay for snipers
	  below center   elimination notification ("ELIMINATED <name>", HEADSHOT tag)
	  around center  directional damage indicators + red edge flash when hit
	  top-right      kill feed

	Faction theme: Immune = clean white/medical blue; Pathogen = toxic green/magenta.
	Reads WeaponController:GetHudState() every frame; listens to CombatFeedback and KillFeed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local WeaponRegistry = require(Shared.Weapons.WeaponRegistry)
local StatusEffects = require(Shared.Weapons.StatusEffects)
local Abilities = require(Shared.Weapons.Abilities)
local Ultimates = require(Shared.Weapons.Ultimates)
local Melee = require(Shared.Weapons.Melee)
local Medals = require(Shared.Weapons.Medals)
local DamageNumbers = require(script.Parent.DamageNumbers)
local SoundLibrary = require(Shared.Weapons.SoundLibrary)

local localPlayer = Players.LocalPlayer

local CombatHudController = { Priority = 70 }

local THEMES = {
	Immune = {
		primary = Color3.fromRGB(235, 242, 250),
		accent = Color3.fromRGB(60, 160, 255),
		panel = Color3.fromRGB(12, 22, 36),
		font = Enum.Font.GothamBold,
	},
	Pathogen = {
		primary = Color3.fromRGB(205, 255, 150),
		accent = Color3.fromRGB(220, 70, 200),
		panel = Color3.fromRGB(22, 14, 26),
		font = Enum.Font.GothamBlack,
	},
}
local ENEMY_COLOR = Color3.fromRGB(255, 80, 80)
local TEAM_COLORS = {
	Immune = Color3.fromRGB(110, 190, 255),
	Pathogen = Color3.fromRGB(170, 255, 90),
}

local gui: ScreenGui
local ui: { [string]: any } = {}
local theme = THEMES.Immune
local currentFaction = ""

-- ===== builders =====

local function make(className: string, props: { [string]: any }, children: { Instance }?): any
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function corner(r: number): Instance
	return make("UICorner", { CornerRadius = UDim.new(0, r) })
end

local function label(props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		TextColor3 = theme.primary,
		Font = theme.font,
		TextScaled = false,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in props do
		base[k] = v
	end
	return make("TextLabel", base)
end

-- Player crosshair settings (SettingsConfig: CrosshairColor/Size/Opacity/Dot).
local CROSSHAIR_COLORS = {
	Color3.new(1, 1, 1),
	Color3.fromRGB(80, 255, 110),
	Color3.fromRGB(70, 230, 255),
	Color3.fromRGB(255, 225, 40),
	Color3.fromRGB(255, 80, 230),
}
local crossStyle = { color = CROSSHAIR_COLORS[1], size = 1, opacity = 1, dot = true }
local settingsSystem: any = nil

local function readCrosshairSettings()
	if settingsSystem == nil then
		local ok, s = pcall(Loader.get, "SettingsController")
		settingsSystem = if ok and s then s else false
	end
	if not settingsSystem then
		return
	end
	local function get(id: string): any
		local ok, v = pcall(settingsSystem.Get, settingsSystem, id)
		return if ok then v else nil
	end
	local colorIndex = get("CrosshairColor")
	crossStyle.color = CROSSHAIR_COLORS[if type(colorIndex) == "number"
		then math.clamp(math.floor(colorIndex + 0.5), 1, #CROSSHAIR_COLORS)
		else 1]
	local size = get("CrosshairSize")
	crossStyle.size = if type(size) == "number" then size else 1
	local opacity = get("CrosshairOpacity")
	crossStyle.opacity = if type(opacity) == "number" then opacity else 1
	local dot = get("CrosshairDot")
	crossStyle.dot = dot ~= false
end

local function applyCrosshairStyle()
	if not ui.crossLines then
		return
	end
	local length = math.floor(9 * crossStyle.size + 0.5)
	local thickness = math.max(1, math.floor(2 * math.sqrt(crossStyle.size) + 0.5))
	for _, line in ui.crossLines do
		local vertical = line:GetAttribute("DirX") == 0
		line.Size = if vertical then UDim2.fromOffset(thickness, length) else UDim2.fromOffset(length, thickness)
		line.BackgroundColor3 = crossStyle.color
		line.BackgroundTransparency = 1 - crossStyle.opacity
	end
	ui.crossDot.BackgroundColor3 = crossStyle.color
	ui.crossDot.BackgroundTransparency = 1 - crossStyle.opacity
end

local function buildCrosshair(parent: Instance)
	local holder = make("Frame", {
		Name = "Crosshair",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local lines = {}
	for i, dir in { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) } do
		local vertical = dir.X == 0
		lines[i] = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = if vertical then UDim2.fromOffset(2, 9) else UDim2.fromOffset(9, 2),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Parent = holder,
		}, { make("UIStroke", { Thickness = 1, Transparency = 0.4, Color = Color3.new(0, 0, 0) }) })
		lines[i]:SetAttribute("DirX", dir.X)
		lines[i]:SetAttribute("DirY", dir.Y)
	end
	local dot = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(3, 3),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = holder,
	}, { corner(2) })
	-- hit marker: four diagonal ticks
	local hit = make("Frame", {
		Name = "Hitmarker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(28, 28),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = holder,
	})
	for _, rot in { 45, 135, 225, 315 } do
		local r = math.rad(rot)
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.cos(r) * 10, 0.5, math.sin(r) * 10),
			Size = UDim2.fromOffset(8, 2),
			Rotation = rot,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Parent = hit,
		})
	end
	-- charge ring
	local charge = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = holder,
	}, { corner(22), make("UIStroke", { Thickness = 3, Color = Color3.new(1, 1, 1), Transparency = 0.2 }) })
	ui.crosshair = holder
	ui.crossLines = lines
	ui.crossDot = dot
	ui.hitmarker = hit
	ui.charge = charge
end

local function buildScope(parent: Instance)
	local scope = make("Frame", {
		Name = "Scope",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 0,
		Parent = parent,
	})
	-- black surround: four panels around a centered square the height of the screen
	local function panel(props: { [string]: any })
		props.BackgroundColor3 = Color3.new(0, 0, 0)
		props.BorderSizePixel = 0
		props.Parent = scope
		return make("Frame", props)
	end
	-- side panels, resized per frame to the area outside the scope circle
	local left =
		panel({ AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromScale(0, 0), Size = UDim2.new(0.2, 0, 1, 0) })
	local right =
		panel({ AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.2, 0, 1, 0) })
	local ring = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.96, 0.96),
		BackgroundTransparency = 1,
		Parent = scope,
	}, {
		make("UIAspectRatioConstraint", { AspectRatio = 1 }),
		corner(10000),
		make("UIStroke", { Thickness = 60, Color = Color3.new(0, 0, 0) }),
	})
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		Parent = ring,
	})
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 1, 1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		Parent = ring,
	})
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = Color3.fromRGB(255, 60, 60),
		BorderSizePixel = 0,
		Parent = ring,
	}, { corner(2) })
	ui.scope = scope
	ui.scopeLeft = left
	ui.scopeRight = right
	ui.scopeRing = ring
end

local function buildAmmo(parent: Instance)
	local panel = make("Frame", {
		Name = "Ammo",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(280, 112),
		BackgroundTransparency = 0.35,
		BackgroundColor3 = theme.panel,
		Parent = parent,
	}, { corner(8) })
	ui.ammoPanel = panel
	ui.weaponName =
		label({ Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 18), TextSize = 14, Parent = panel })
	ui.mag =
		label({ Position = UDim2.fromOffset(14, 26), Size = UDim2.fromOffset(110, 44), TextSize = 40, Parent = panel })
	ui.reserve = label({
		Position = UDim2.fromOffset(120, 42),
		Size = UDim2.fromOffset(80, 24),
		TextSize = 20,
		TextTransparency = 0.35,
		Parent = panel,
	})
	ui.fireMode = label({
		Position = UDim2.new(1, -90, 0, 44),
		Size = UDim2.fromOffset(76, 20),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = panel,
	})
	local bar = make("Frame", {
		Position = UDim2.fromOffset(14, 74),
		Size = UDim2.new(1, -28, 0, 3),
		BackgroundTransparency = 0.7,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = panel,
	})
	ui.reloadFill = make(
		"Frame",
		{ Size = UDim2.fromScale(0, 1), BackgroundColor3 = theme.accent, BorderSizePixel = 0, Parent = bar }
	)
	ui.reloadBar = bar
	ui.grenade =
		label({ Position = UDim2.fromOffset(14, 84), Size = UDim2.fromOffset(130, 18), TextSize = 13, Parent = panel })
	ui.ability = label({
		Position = UDim2.new(1, -144, 0, 84),
		Size = UDim2.fromOffset(130, 18),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = panel,
	})

	-- ultimate meter: a thin bar riding on top of the ammo panel
	local ult = make("Frame", {
		Name = "Ultimate",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 0, -6),
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 0.35,
		BackgroundColor3 = theme.panel,
		Parent = panel,
	}, { corner(6) })
	ui.ultFill = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = theme.accent,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Parent = ult,
	}, { corner(6) })
	ui.ultLabel = label({
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		TextSize = 12,
		Parent = ult,
	})
	ui.ult = ult
end

local function buildHealth(parent: Instance)
	local panel = make("Frame", {
		Name = "Health",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.fromOffset(300, 46),
		BackgroundTransparency = 0.35,
		BackgroundColor3 = theme.panel,
		Parent = parent,
	}, { corner(8) })
	local back = make("Frame", {
		Position = UDim2.fromOffset(12, 26),
		Size = UDim2.new(1, -24, 0, 8),
		BackgroundColor3 = Color3.fromRGB(40, 40, 50),
		BorderSizePixel = 0,
		Parent = panel,
	}, { corner(4) })
	ui.healthTrail = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 120, 120),
		BorderSizePixel = 0,
		Parent = back,
	}, { corner(4) })
	ui.healthFill = make(
		"Frame",
		{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = theme.accent, BorderSizePixel = 0, Parent = back },
		{ corner(4) }
	)
	ui.healthText =
		label({ Position = UDim2.fromOffset(12, 4), Size = UDim2.fromOffset(120, 20), TextSize = 16, Parent = panel })
	ui.healthPanel = panel
	ui.statusRow = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -78),
		Size = UDim2.fromOffset(300, 22),
		BackgroundTransparency = 1,
		Parent = parent,
	}, { make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }) })
end

local function buildFeed(parent: Instance)
	ui.feed = make("Frame", {
		Name = "KillFeed",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 24),
		Size = UDim2.fromOffset(380, 200),
		BackgroundTransparency = 1,
		Parent = parent,
	}, {
		make("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	ui.notify = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 60),
		Size = UDim2.fromOffset(500, 28),
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Parent = parent,
	})
	-- kill medals stack under the notify line (MedalService)
	ui.medals = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, 92),
		Size = UDim2.fromOffset(420, 90),
		BackgroundTransparency = 1,
		Parent = parent,
	}, {
		make("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 3),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	ui.indicators = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = parent })
	ui.flash = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = parent,
	}, {
		make("UIStroke", { Thickness = 40, Color = Color3.fromRGB(200, 0, 0), Transparency = 1 }),
	})
end

local function build()
	if gui then
		gui:Destroy()
	end
	gui = make("ScreenGui", {
		Name = "CombatHud",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = localPlayer:WaitForChild("PlayerGui"),
	})
	table.clear(ui)
	buildScope(gui)
	buildCrosshair(gui)
	applyCrosshairStyle()
	buildAmmo(gui)
	buildHealth(gui)
	buildFeed(gui)
end

-- ===== feedback =====

local hitmarkerUntil = 0

local function showHitmarker(color: Color3, big: boolean)
	local hit = ui.hitmarker
	hit.Visible = true
	for _, tick in hit:GetChildren() do
		if tick:IsA("Frame") then
			tick.BackgroundColor3 = color
		end
	end
	hit.Size = UDim2.fromOffset(if big then 40 else 32, if big then 40 else 32)
	TweenService:Create(hit, TweenInfo.new(0.12), { Size = UDim2.fromOffset(26, 26) }):Play()
	hitmarkerUntil = os.clock() + CombatConfig.Feedback.HitmarkerTime * (if big then 1.8 else 1)
end

local function notify(text: string, color: Color3)
	local n = ui.notify
	n.Text = text
	n.TextColor3 = color
	n.TextTransparency = 0
	n.TextStrokeTransparency = 0.5
	n.Size = UDim2.fromOffset(560, 32)
	TweenService:Create(n, TweenInfo.new(0.15), { Size = UDim2.fromOffset(500, 28) }):Play()
	task.delay(1.6, function()
		if n.Text == text then
			TweenService:Create(n, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local medalOrder = 0
local function showMedal(name: string, xp: number?, color: Color3)
	local holder = ui.medals
	if not holder then
		return
	end
	medalOrder += 1
	local rows = {}
	for _, child in holder:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(rows, child)
		end
	end
	if #rows >= 3 then
		table.sort(rows, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		rows[1]:Destroy()
	end
	local row = label({
		LayoutOrder = medalOrder,
		Size = UDim2.fromOffset(420, 26),
		Text = if xp then `{name}  +{xp}` else name,
		TextSize = 22,
		TextColor3 = color,
		Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		Parent = holder,
	})
	row.TextSize = 28
	TweenService:Create(row, TweenInfo.new(0.2), { TextSize = 20 }):Play()
	task.delay(2.2, function()
		if row.Parent then
			TweenService:Create(row, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.wait(0.45)
			row:Destroy()
		end
	end)
end

local function damageIndicator(from: Vector3?)
	-- edge flash
	local stroke = ui.flash:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0.55
		TweenService:Create(stroke, TweenInfo.new(0.5), { Transparency = 1 }):Play()
	end
	if not from then
		return
	end
	local cam = Workspace.CurrentCamera
	local rel = cam.CFrame:PointToObjectSpace(from)
	local angle = math.atan2(rel.X, -rel.Z) -- 0 = in front, + = right
	local arc = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, math.sin(angle) * 120, 0.5, -math.cos(angle) * 120),
		Size = UDim2.fromOffset(70, 8),
		Rotation = math.deg(angle),
		BackgroundColor3 = ENEMY_COLOR,
		BorderSizePixel = 0,
		Parent = ui.indicators,
	}, { corner(4) })
	arc:SetAttribute("WorldX", from.X)
	arc:SetAttribute("WorldZ", from.Z)
	local life = CombatConfig.Feedback.DamageIndicatorLife
	TweenService
		:Create(
			arc,
			TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ BackgroundTransparency = 1 }
		)
		:Play()
	task.delay(life, function()
		arc:Destroy()
	end)
end

local function addFeedEntry(entry: any)
	local def = WeaponRegistry.get(entry.weaponId)
	local weaponName = if def
		then def.displayName
		else (Abilities[entry.weaponId] and Abilities[entry.weaponId].displayName or entry.weaponId)
	for _, ult in Ultimates.ByFaction do
		if ult.id == entry.weaponId then
			weaponName = string.upper(ult.displayName)
		end
	end
	if Melee.ById[entry.weaponId] then
		weaponName = Melee.ById[entry.weaponId].displayName
	end
	local row = make("Frame", {
		Size = UDim2.fromOffset(380, 24),
		BackgroundTransparency = 0.45,
		BackgroundColor3 = theme.panel,
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = -math.floor(os.clock() * 100),
		Parent = ui.feed,
	}, {
		corner(4),
		make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
		}),
	})
	local function piece(text: string, color: Color3, size: number)
		label({
			Text = text,
			TextColor3 = color,
			TextSize = size,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 24),
			Parent = row,
		})
	end
	local involvesMe = entry.killer == localPlayer.DisplayName or entry.victim == localPlayer.DisplayName
	if entry.killer then
		piece(entry.killer, TEAM_COLORS[entry.killerTeam] or Color3.new(1, 1, 1), 15)
		if entry.assists and entry.assists > 0 then
			piece(`+{entry.assists}`, Color3.fromRGB(200, 200, 200), 12)
		end
	end
	piece(`[{weaponName}]`, Color3.fromRGB(220, 220, 220), 12)
	if entry.headshot then
		piece("HEADSHOT", Color3.fromRGB(255, 210, 80), 11)
	end
	piece(entry.victim, TEAM_COLORS[entry.victimTeam] or Color3.new(1, 1, 1), 15)
	if involvesMe then
		row.BackgroundColor3 = Color3.fromRGB(70, 60, 20)
	end
	-- cap
	local rows = {}
	for _, c in ui.feed:GetChildren() do
		if c:IsA("Frame") then
			table.insert(rows, c)
		end
	end
	table.sort(rows, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = CombatConfig.Feedback.KillFeedSize + 1, #rows do
		rows[i]:Destroy()
	end
	task.delay(CombatConfig.Feedback.KillFeedLife, function()
		if row.Parent then
			row:Destroy()
		end
	end)
end

-- ===== rejected-shot readout (Studio tuning aid) =====

local rejectTimes: { number } = {}
local function showReject(reason: any)
	if not (CombatConfig.Feedback.ShowRejectsInStudio and RunService:IsStudio()) or not gui then
		return
	end
	local now = os.clock()
	table.insert(rejectTimes, now)
	while rejectTimes[1] and now - rejectTimes[1] > 10 do
		table.remove(rejectTimes, 1)
	end
	if not ui.rejects then
		ui.rejects = label({
			Name = "RejectReadout",
			Position = UDim2.fromOffset(12, 60),
			Size = UDim2.fromOffset(420, 16),
			TextSize = 12,
			TextColor3 = Color3.fromRGB(255, 170, 60),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = gui,
		})
	end
	ui.rejects.Text = `[studio] server rejected shot: {tostring(reason)}  ({#rejectTimes} in 10 s)`
	ui.rejects.Visible = true
	task.delay(4, function()
		if ui.rejects and os.clock() - now >= 3.9 then
			ui.rejects.Visible = false
		end
	end)
end

-- ===== death recap =====

local function clearRecap()
	if ui.recap then
		ui.recap:Destroy()
		ui.recap = nil
	end
end

local function weaponName(id: any): string
	local def = if type(id) == "string" then WeaponRegistry.get(id) else nil
	if def then
		return def.displayName
	end
	local ability = if type(id) == "string" then Abilities[id] else nil
	if ability then
		return ability.displayName
	end
	for _, ult in Ultimates.ByFaction do
		if ult.id == id then
			return ult.displayName
		end
	end
	if type(id) == "string" and Melee.ById[id] then
		return Melee.ById[id].displayName
	end
	return if type(id) == "string" then id else "?"
end

local function showRecap(data: any)
	clearRecap()
	if not gui then
		return
	end
	local entries = if type(data.entries) == "table" then data.entries else {}
	local lines = math.min(#entries, 4)
	local panel = make("Frame", {
		Name = "DeathRecap",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.86, 0),
		Size = UDim2.fromOffset(420, 62 + lines * 22),
		BackgroundColor3 = theme.panel,
		BackgroundTransparency = 0.15,
		Parent = gui,
	}, { corner(8), make("UIStroke", { Color = ENEMY_COLOR, Transparency = 0.4 }) })
	ui.recap = panel

	local headline = if data.self
		then "YOU ELIMINATED YOURSELF"
		elseif type(data.killer) == "string" then `ELIMINATED BY {string.upper(data.killer)}`
		else "ELIMINATED"
	label({
		Text = headline,
		TextColor3 = ENEMY_COLOR,
		TextSize = 18,
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel,
	})
	local detail = weaponName(data.weaponId)
	if data.headshot then
		detail ..= "  ·  HEADSHOT"
	end
	if type(data.killerHealth) == "number" then
		detail ..= `  ·  they had {data.killerHealth} HP left`
	end
	label({
		Text = detail,
		TextSize = 13,
		Position = UDim2.fromOffset(12, 32),
		Size = UDim2.new(1, -24, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTransparency = 0.15,
		Parent = panel,
	})
	for i = 1, lines do
		local e = entries[i]
		local color = TEAM_COLORS[e.team] or theme.primary
		local heads = if (e.headshots or 0) > 0 then `, {e.headshots} head` else ""
		label({
			Text = `{e.name}  ·  {weaponName(e.weaponId)}  ·  {e.hits} hits{heads}`,
			TextColor3 = color,
			TextSize = 12,
			Position = UDim2.fromOffset(12, 36 + i * 22),
			Size = UDim2.new(1, -90, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = panel,
		})
		label({
			Text = `-{e.amount}`,
			TextColor3 = ENEMY_COLOR,
			TextSize = 14,
			Position = UDim2.new(1, -78, 0, 36 + i * 22),
			Size = UDim2.fromOffset(66, 18),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = panel,
		})
	end
	task.delay(CombatConfig.Feedback.DeathRecapTime, function()
		if ui.recap == panel then
			clearRecap()
		end
	end)
end

local function onFeedback(kind: string, data: any)
	if type(data) ~= "table" then
		return
	end
	if kind == "hit" then
		local headshot = data.zone == "Head"
		local color = if data.killed
			then ENEMY_COLOR
			elseif headshot then Color3.fromRGB(255, 210, 80)
			else Color3.new(1, 1, 1)
		showHitmarker(color, data.killed or headshot)
		SoundLibrary.play(if headshot then "HeadshotMarker" else "Hitmarker", nil)
		if typeof(data.position) == "Vector3" and type(data.damage) == "number" then
			DamageNumbers.show(data.position, data.damage, headshot, data.killed == true)
		end
	elseif kind == "kill" then
		notify(
			if data.headshot then `ELIMINATED {data.victim}  ·  HEADSHOT` else `ELIMINATED {data.victim}`,
			if data.headshot then Color3.fromRGB(255, 210, 80) else theme.primary
		)
		SoundLibrary.play("KillConfirm", nil)
	elseif kind == "assist" then
		notify(`ASSIST  {data.victim}`, theme.accent)
	elseif kind == "reject" then
		showReject(data.reason)
	elseif kind == "death" then
		showRecap(data)
	elseif kind == "unlock" then
		notify(`UNLOCKED  {data.text}`, Color3.fromRGB(255, 210, 80))
		SoundLibrary.play("KillConfirm", nil)
	elseif kind == "medal" then
		local medal = Medals.ById[data.id]
		showMedal(tostring(data.name), data.xp, if medal then medal.Color else theme.accent)
		SoundLibrary.play("Medal", nil)
	elseif kind == "ult_ready" then
		notify(`{string.upper(tostring(data.name))} READY  ·  PRESS X`, theme.accent)
	elseif kind == "ammo_pickup" then
		notify("+ AMMO", Color3.fromRGB(120, 255, 170))
	elseif kind == "resupply" then
		notify("AMMO RESUPPLIED", Color3.fromRGB(120, 255, 170))
	elseif kind == "damaged" then
		damageIndicator(data.from)
		SoundLibrary.play("DamageTaken", nil)
	end
end

-- ===== per frame =====

local lastHealth = 100

local function applyTheme(faction: string)
	if faction == currentFaction then
		return
	end
	currentFaction = faction
	theme = THEMES[faction] or THEMES.Immune
	build()
end

local function update(dt: number)
	local wc = Loader.get("WeaponController")
	local state = wc and wc:GetHudState()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if state then
		applyTheme(state.faction)
	end
	if not gui then
		return
	end
	local alive = humanoid ~= nil and humanoid.Health > 0
	gui.Enabled = alive and state ~= nil

	if not state or not humanoid then
		return
	end

	-- crosshair: pixel gap from real spread angle and current FOV
	local viewport = Workspace.CurrentCamera.ViewportSize
	local pxPerDeg = viewport.Y / math.max(state.fov, 1)
	local gap = math.clamp(state.spread * pxPerDeg, 3, 160)
	local hideCross = state.sprinting or state.scoped or state.ads > 0.6
	for _, line in ui.crossLines do
		local dx, dy = line:GetAttribute("DirX"), line:GetAttribute("DirY")
		line.Position = UDim2.fromOffset(dx * (gap + 5 * crossStyle.size), dy * (gap + 5 * crossStyle.size))
		line.Visible = not hideCross
	end
	ui.crossDot.Visible = crossStyle.dot and not state.sprinting and not state.scoped
	if os.clock() > hitmarkerUntil then
		ui.hitmarker.Visible = false
	end
	ui.charge.Visible = state.charge ~= nil
	if state.charge then
		local stroke = ui.charge:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if state.charge >= 1 then state.glow else Color3.new(1, 1, 1)
			stroke.Transparency = 1 - state.charge * 0.8
		end
		local size = 70 - 30 * state.charge
		ui.charge.Size = UDim2.fromOffset(size, size)
	end

	-- scope
	ui.scope.Visible = state.scoped
	if state.scoped then
		local side = math.max(0, (viewport.X - viewport.Y * 0.96) / 2)
		ui.scopeLeft.Size = UDim2.new(0, side + 2, 1, 0)
		ui.scopeRight.Size = UDim2.new(0, side + 2, 1, 0)
		-- stroke must cover the square's corners outside the circle (~0.21 of its size)
		local stroke = ui.scopeRing:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Thickness = viewport.Y * 0.22
		end
	end

	-- ammo
	ui.weaponName.Text = string.upper(state.weaponName)
	ui.mag.Text = tostring(state.mag)
	ui.mag.TextColor3 = if state.mag == 0
		then ENEMY_COLOR
		elseif state.mag <= math.ceil(state.magSize * 0.25) then Color3.fromRGB(255, 200, 80)
		else theme.primary
	ui.reserve.Text = `/ {state.reserve}`
	ui.fireMode.Text = string.upper(state.fireMode)
	ui.reloadBar.Visible = state.reloading
	ui.reloadFill.Size = UDim2.fromScale(state.reloadProgress or 0, 1)
	ui.grenade.Text = `{state.grenadeName}  ×{state.grenades}`
	if state.abilityRemaining > 0 then
		ui.ability.Text = `{state.abilityName}  {math.ceil(state.abilityRemaining)}s`
		ui.ability.TextTransparency = 0.45
	else
		ui.ability.Text = `{state.abilityName}  [F]`
		ui.ability.TextTransparency = 0
	end

	-- ultimate
	local ultDef = Ultimates.forFaction(localPlayer:GetAttribute("Team") :: string?)
	if ui.ult then
		ui.ult.Visible = ultDef ~= nil
		local ultCharge = (localPlayer:GetAttribute("UltCharge") :: number?) or 0
		local ready = ultCharge >= Ultimates.Charge.Max
		ui.ultFill.Size = UDim2.fromScale(math.clamp(ultCharge / Ultimates.Charge.Max, 0, 1), 1)
		ui.ultFill.BackgroundTransparency = if ready then 0.05 + math.abs(math.sin(os.clock() * 4)) * 0.3 else 0.35
		if ultDef then
			ui.ultLabel.Text = if ready
				then `{string.upper(ultDef.displayName)} READY  [X]`
				else `{string.upper(ultDef.displayName)}  {math.floor(ultCharge)}%`
		end
	end

	-- health
	local frac = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
	ui.healthFill.Size = UDim2.fromScale(frac, 1)
	ui.healthFill.BackgroundColor3 = if frac < 0.3 then ENEMY_COLOR else theme.accent
	local trail = ui.healthTrail.Size.X.Scale
	if trail > frac then
		trail = math.max(frac, trail - dt * 0.6)
	else
		trail = frac
	end
	ui.healthTrail.Size = UDim2.fromScale(trail, 1)
	ui.healthText.Text = `{math.ceil(humanoid.Health)}`
	if humanoid.Health > lastHealth then
		ui.healthFill.BackgroundColor3 = Color3.fromRGB(120, 255, 170)
	end
	lastHealth = humanoid.Health

	-- statuses
	if character then
		local wanted: { [string]: boolean } = {}
		for kind, def in StatusEffects do
			local stacks = character:GetAttribute("Status_" .. kind)
			if type(stacks) == "number" and stacks > 0 then
				wanted[kind] = true
				local chip = ui.statusRow:FindFirstChild(kind)
				if not chip then
					chip = label({
						Name = kind,
						Text = def.label,
						TextColor3 = Color3.new(0, 0, 0),
						TextSize = 11,
						TextXAlignment = Enum.TextXAlignment.Center,
						BackgroundTransparency = 0,
						BackgroundColor3 = def.color,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromOffset(0, 20),
						Parent = ui.statusRow,
					})
					make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = chip })
					corner(4).Parent = chip
				end
				chip.Text = if stacks > 1 then `{def.label} ×{stacks}` else def.label
			end
		end
		for _, chip in ui.statusRow:GetChildren() do
			if chip:IsA("TextLabel") and not wanted[chip.Name] then
				chip:Destroy()
			end
		end
	end
end

function CombatHudController:Start()
	Remotes.event(Remotes.Names.CombatFeedback).OnClientEvent:Connect(onFeedback)
	Remotes.event(Remotes.Names.KillFeed).OnClientEvent:Connect(function(entry)
		if gui and type(entry) == "table" then
			addFeedEntry(entry)
		end
	end)
	RunService.RenderStepped:Connect(update)
	localPlayer.CharacterAdded:Connect(clearRecap)
	readCrosshairSettings()
	applyCrosshairStyle()
	if settingsSystem and settingsSystem.Changed then
		settingsSystem.Changed:Connect(function(id: string)
			if string.sub(id, 1, 9) == "Crosshair" then
				readCrosshairSettings()
				applyCrosshairStyle()
			end
		end)
	end
end

return CombatHudController
