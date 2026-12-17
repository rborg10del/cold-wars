--!strict
--[[
	SettingsController (ModuleScript, StarterPlayerScripts.Client.Controllers.SettingsController)

	Player settings panel (key P, or the gear button top-right): look/aim
	sensitivity, field of view, camera bob, floating particles, heartbeat pulse.
	Definitions live in Shared/Config/SettingsConfig. Values load from the
	player attributes "Setting_<Id>" (ProfileService publishes the saved
	profile), apply immediately on change, and are saved with the SaveSettings
	remote after a short debounce.

	API:
		SettingsController:Get(id): number | boolean
		SettingsController.Changed: Signal(id, value)
		SettingsController:Toggle(open?)
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loader = require(Shared.Util.Loader)
local Remotes = require(Shared.Net.Remotes)
local SettingsConfig = require(Shared.Config.SettingsConfig)
local Signal = require(Shared.Util.Signal)

local player = Players.LocalPlayer

local SettingsController = {
	Priority = 75,
	Changed = Signal.new(),
}

local values: { [string]: number | boolean } = {}
for _, setting in SettingsConfig.List do
	values[setting.Id] = setting.Default
end

local dirty: { [string]: number | boolean } = {}
local saveToken = 0
local panel: Frame? = nil
local refreshers: { [string]: () -> () } = {}

function SettingsController:Get(id: string): number | boolean
	local value = values[id]
	if value == nil then
		local setting = SettingsConfig.ById[id]
		return if setting then setting.Default else 0
	end
	return value
end

local function apply(id: string)
	local value = values[id]
	local camera = Loader.get("CameraController")
	local ambience = Loader.get("AmbienceController")
	if id == "LookSensitivity" then
		camera:SetSensitivityMultiplier("Settings", value :: number)
	elseif id == "FieldOfView" then
		camera:SetBaseFov(value :: number)
	elseif id == "CameraBob" then
		camera:SetBobScale(value :: number)
	elseif id == "AmbientParticles" then
		ambience:SetMotesEnabled(value == true)
	elseif id == "HeartbeatPulse" then
		ambience:SetPulseEnabled(value == true)
	elseif id == "AmbienceVolume" then
		ambience:SetAmbienceVolume(value :: number)
	end
	SettingsController.Changed:Fire(id, value)
end

local function scheduleSave()
	saveToken += 1
	local token = saveToken
	task.delay(SettingsConfig.SaveDebounce, function()
		if token ~= saveToken or next(dirty) == nil then
			return
		end
		local payload = dirty
		dirty = {}
		Remotes.event(Remotes.Names.SaveSettings):FireServer(payload)
	end)
end

local function set(id: string, raw: any, save: boolean)
	local clean = SettingsConfig.sanitize(id, raw)
	if clean == nil or values[id] == clean then
		return
	end
	values[id] = clean
	apply(id)
	local refresh = refreshers[id]
	if refresh then
		refresh()
	end
	if save then
		dirty[id] = clean
		scheduleSave()
	end
end

------------------------------------------------------------------------
-- UI
------------------------------------------------------------------------

local TEXT = Color3.fromRGB(235, 240, 245)
local DIM = Color3.fromRGB(150, 160, 175)
local ACCENT = Color3.fromRGB(90, 170, 255)
local BG = Color3.fromRGB(14, 17, 22)

local function label(parent: Instance, text: string, size: UDim2, position: UDim2, color: Color3?, xAlign: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = position
	l.Font = Enum.Font.GothamBold
	l.TextSize = 16
	l.TextColor3 = color or TEXT
	l.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	return l
end

local function sliderRow(parent: Instance, setting: SettingsConfig.Setting, order: number)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -8, 0, 52)
	row.LayoutOrder = order
	row.Parent = parent
	label(row, setting.Label, UDim2.new(0.7, 0, 0, 22), UDim2.fromOffset(0, 0))
	local valueLabel = label(row, "", UDim2.new(0.3, 0, 0, 22), UDim2.fromScale(0.7, 0), ACCENT, Enum.TextXAlignment.Right)

	local track = Instance.new("TextButton")
	track.Text = ""
	track.AutoButtonColor = false
	track.BackgroundColor3 = Color3.fromRGB(45, 52, 62)
	track.Size = UDim2.new(1, 0, 0, 8)
	track.Position = UDim2.fromOffset(0, 32)
	track.Parent = row
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = track
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = ACCENT
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track
	corner:Clone().Parent = fill
	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(18, 18)
	knob.BackgroundColor3 = TEXT
	knob.Position = UDim2.fromScale(0, 0.5)
	knob.Parent = track
	corner:Clone().Parent = knob

	local min, max = setting.Min or 0, setting.Max or 1
	refreshers[setting.Id] = function()
		local value = values[setting.Id] :: number
		local alpha = (value - min) / (max - min)
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.fromScale(alpha, 0.5)
		valueLabel.Text = SettingsConfig.display(setting, value)
	end
	refreshers[setting.Id]()

	local dragging = false
	local function setFromX(x: number)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		set(setting.Id, min + (max - min) * alpha, true)
	end
	track.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local function toggleRow(parent: Instance, setting: SettingsConfig.Setting, order: number)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -8, 0, 36)
	row.LayoutOrder = order
	row.Parent = parent
	label(row, setting.Label, UDim2.new(0.7, 0, 1, 0), UDim2.fromOffset(0, 0))
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.fromScale(1, 0.5)
	button.Size = UDim2.fromOffset(72, 28)
	button.Font = Enum.Font.GothamBlack
	button.TextSize = 14
	button.TextColor3 = TEXT
	button.Parent = row
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button
	refreshers[setting.Id] = function()
		local on = values[setting.Id] == true
		button.Text = if on then "ON" else "OFF"
		button.BackgroundColor3 = if on then ACCENT else Color3.fromRGB(60, 66, 76)
	end
	refreshers[setting.Id]()
	button.Activated:Connect(function()
		set(setting.Id, not (values[setting.Id] == true), true)
	end)
end

function SettingsController:Toggle(open: boolean?)
	if not panel then
		return
	end
	local show = if open == nil then not panel.Visible else open
	panel.Visible = show
	Loader.get("CameraController"):SetMouseUnlocked("Settings", show)
end

local function buildGui()
	local screen = Instance.new("ScreenGui")
	screen.Name = "Settings"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 20
	screen.Parent = player:WaitForChild("PlayerGui")

	local gear = Instance.new("TextButton")
	gear.Name = "Gear"
	gear.AnchorPoint = Vector2.new(1, 0)
	gear.Position = UDim2.new(1, -12, 0, 52)
	gear.Size = UDim2.fromOffset(36, 36)
	gear.BackgroundColor3 = BG
	gear.BackgroundTransparency = 0.3
	gear.Text = "⚙"
	gear.TextScaled = true
	gear.TextColor3 = TEXT
	gear.Parent = screen
	local gearCorner = Instance.new("UICorner")
	gearCorner.CornerRadius = UDim.new(1, 0)
	gearCorner.Parent = gear
	gear.Activated:Connect(function()
		SettingsController:Toggle()
	end)

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.new(0, 420, 0.85, 0) -- list scrolls when settings outgrow it (weapons thread added crosshair/accessibility rows)
	frame.BackgroundColor3 = BG
	frame.BackgroundTransparency = 0.08
	frame.Visible = false
	frame.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 22)
	padding.PaddingRight = UDim.new(0, 22)
	padding.PaddingTop = UDim.new(0, 16)
	padding.PaddingBottom = UDim.new(0, 16)
	padding.Parent = frame
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(420, 640)
	constraint.Parent = frame

	local title = label(frame, "SETTINGS", UDim2.new(1, -40, 0, 28), UDim2.fromOffset(0, 0))
	title.TextSize = 22
	title.Font = Enum.Font.GothamBlack
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.fromScale(1, 0)
	close.Size = UDim2.fromOffset(28, 28)
	close.BackgroundTransparency = 1
	close.Text = "✕"
	close.TextColor3 = DIM
	close.TextSize = 20
	close.Font = Enum.Font.GothamBold
	close.Parent = frame
	close.Activated:Connect(function()
		SettingsController:Toggle(false)
	end)

	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 40)
	list.Size = UDim2.new(1, 0, 1, -64)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 4
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = list

	for i, setting in SettingsConfig.List do
		if setting.Kind == "Slider" then
			sliderRow(list, setting, i)
		else
			toggleRow(list, setting, i)
		end
	end
	local hint = label(frame, "Press P to close · saved to your profile", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 1, -18), DIM)
	hint.TextSize = 13
	hint.Font = Enum.Font.Gotham

	panel = frame
end

function SettingsController:Start()
	buildGui()

	-- Saved values from the profile (published by ProfileService as attributes).
	local function loadFromAttributes()
		for _, setting in SettingsConfig.List do
			local saved = player:GetAttribute(`Setting_{setting.Id}`)
			if saved ~= nil then
				set(setting.Id, saved, false)
			end
		end
	end
	for _, setting in SettingsConfig.List do
		apply(setting.Id) -- defaults right away
	end
	loadFromAttributes()
	player:GetAttributeChangedSignal("SettingsLoaded"):Connect(loadFromAttributes)

	ContextActionService:BindAction("ColdWarsSettings", function(_, state)
		if state == Enum.UserInputState.Begin then
			SettingsController:Toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.P)
end

return SettingsController
