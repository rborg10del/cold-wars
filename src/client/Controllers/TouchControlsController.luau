--!strict
--[[
	TouchControlsController (ModuleScript, StarterPlayerScripts.Client.Controllers.TouchControlsController)

	On-screen buttons for phones/tablets. Shown only while the last input was
	touch. Movement buttons are built here (sprint toggle, crouch/slide, prone,
	hold-to-lean); Roblox's own thumbstick and jump button stay in place.

	API (for other systems, e.g. weapons):
		TouchControlsController:AddButton(name, {
			Label: string,
			Slot: string?,          -- TouchConfig.Slots key (default: name)
			Small: boolean?,
			Hold: boolean?,         -- true: callback(true) on press, callback(false) on release
			Callback: (began: boolean) -> (),
		}): GuiButton
		TouchControlsController:SetButtonActive(name, active)  -- highlight (toggles)
		TouchControlsController:IsTouch(): boolean
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loader = require(Shared.Util.Loader)
local TouchConfig = require(Shared.Config.TouchConfig)

local player = Players.LocalPlayer

local TouchControlsController = {
	Priority = 70,
}

export type ButtonSpec = {
	Label: string,
	Slot: string?,
	Small: boolean?,
	Hold: boolean?,
	Callback: (began: boolean) -> (),
}

local gui: ScreenGui? = nil
local buttons: { [string]: TextButton } = {}
local pending: { [string]: ButtonSpec } = {}
local sprintOn = false
local stillSince = 0

local IDLE_COLOR = Color3.fromRGB(20, 24, 30)
local ACTIVE_COLOR = Color3.fromRGB(90, 170, 255)

local function isTouchInput(inputType: Enum.UserInputType): boolean
	return inputType == Enum.UserInputType.Touch
end

function TouchControlsController:IsTouch(): boolean
	return gui ~= nil and gui.Enabled
end

local function build(name: string, spec: ButtonSpec): TextButton
	assert(gui, "TouchControls gui not built")
	local slot = TouchConfig.Slots[spec.Slot or name] or Vector2.new(0.8, 0.5)
	local size = if spec.Small then TouchConfig.SmallButtonSize else TouchConfig.ButtonSize

	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.fromScale(slot.X, slot.Y)
	button.Size = UDim2.fromOffset(size, size)
	button.BackgroundColor3 = IDLE_COLOR
	button.BackgroundTransparency = 0.35
	button.AutoButtonColor = false
	button.Text = spec.Label
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextScaled = true
	button.Font = Enum.Font.GothamBold
	button.Active = true

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Transparency = 0.6
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.18, 0)
	padding.PaddingRight = UDim.new(0.18, 0)
	padding.PaddingTop = UDim.new(0.25, 0)
	padding.PaddingBottom = UDim.new(0.25, 0)
	padding.Parent = button

	-- InputBegan + the global InputEnded (not Activated) so holds and multi-touch
	-- work, and a hold is released even if the finger slides off the button.
	local holding: InputObject? = nil
	button.InputBegan:Connect(function(input: InputObject)
		if isTouchInput(input.UserInputType) and not holding then
			holding = input
			button.BackgroundTransparency = 0.1
			spec.Callback(true)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == holding then
			holding = nil
			button.BackgroundTransparency = 0.35
			if spec.Hold then
				spec.Callback(false)
			end
		end
	end)
	button.Destroying:Connect(function()
		ended:Disconnect()
	end)

	button.Parent = gui
	buttons[name] = button
	return button
end

function TouchControlsController:AddButton(name: string, spec: ButtonSpec): TextButton?
	if buttons[name] then
		buttons[name]:Destroy()
	end
	if not gui then
		pending[name] = spec -- built in Start
		return nil
	end
	return build(name, spec)
end

function TouchControlsController:SetButtonActive(name: string, active: boolean)
	local button = buttons[name]
	if button then
		button.BackgroundColor3 = if active then ACTIVE_COLOR else IDLE_COLOR
	end
end

local function setSprint(on: boolean)
	if sprintOn == on then
		return
	end
	sprintOn = on
	Loader.get("MovementController"):PressAction("Sprint", on)
	TouchControlsController:SetButtonActive("Sprint", on)
end

function TouchControlsController:Start()
	local screen = Instance.new("ScreenGui")
	screen.Name = "TouchControls"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 5
	screen.Enabled = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen

	local scale = Instance.new("UIScale")
	scale.Parent = screen
	local function rescale()
		local height = workspace.CurrentCamera.ViewportSize.Y
		scale.Scale = math.clamp(height / 720, 0.8, 1.4)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	local movement = Loader.get("MovementController")
	self:AddButton("Sprint", {
		Label = "RUN",
		Callback = function()
			setSprint(not sprintOn)
		end,
	})
	self:AddButton("Crouch", {
		Label = "DUCK",
		Callback = function(began)
			movement:PressAction("Crouch", began)
		end,
	})
	self:AddButton("Prone", {
		Label = "PRONE",
		Small = true,
		Callback = function(began)
			movement:PressAction("Prone", began)
		end,
	})
	self:AddButton("LeanLeft", {
		Label = "◀",
		Small = true,
		Hold = true,
		Callback = function(began)
			movement:PressAction("LeanLeft", began)
		end,
	})
	self:AddButton("LeanRight", {
		Label = "▶",
		Small = true,
		Hold = true,
		Callback = function(began)
			movement:PressAction("LeanRight", began)
		end,
	})
	for name, spec in pending do
		build(name, spec)
	end
	table.clear(pending)

	-- Show only while the player is actually using touch.
	UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
		if inputType == Enum.UserInputType.Touch then
			screen.Enabled = true
		elseif
			inputType == Enum.UserInputType.Keyboard
			or inputType == Enum.UserInputType.MouseButton1
			or inputType.Name:sub(1, 7) == "Gamepad"
		then
			screen.Enabled = false
			setSprint(false)
		end
	end)

	-- Sprint toggle switches itself off when the player stops moving.
	RunService.Heartbeat:Connect(function()
		if not sprintOn then
			return
		end
		local state = movement:GetState()
		local t = os.clock()
		if state.Speed > 1 then
			stillSince = t
		elseif t - stillSince > TouchConfig.SprintAutoOffDelay then
			setSprint(false)
		end
	end)
	player.CharacterAdded:Connect(function()
		setSprint(false)
	end)
end

return TouchControlsController
