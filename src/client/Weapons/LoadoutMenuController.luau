--!strict
--[[
	LoadoutMenuController (ModuleScript, StarterPlayerScripts.Client.Weapons.LoadoutMenuController)
	Auto-loaded. Class selection menu (key B / gamepad D-pad up). Shows one card per class
	of the local player's faction (Shared/Weapons/Loadouts.Classes) with its primary,
	secondary, grenade and ability. Picking a card calls RequestLoadout; the server
	validates and applies it immediately while spawn-protected, otherwise on next spawn.
	Unlocks the mouse through CameraController:SetMouseUnlocked while open.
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

local localPlayer = Players.LocalPlayer

local LoadoutMenuController = { Priority = 80 }

local gui: ScreenGui? = nil
local status: TextLabel? = nil
local requestRemote: RemoteFunction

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

local function open()
	close()
	local faction = localPlayer:GetAttribute("Team")
	if type(faction) ~= "string" or not Loadouts.Classes[faction] then
		return
	end
	local theme = THEME[faction] or THEME.Immune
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

	local title = textLabel(screen, `{string.upper(faction)} CLASSES`, 28, theme.text, 0, 40, true)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0.12, 0)
	title.Size = UDim2.fromOffset(900, 40)
	title.TextXAlignment = Enum.TextXAlignment.Center

	local hint = textLabel(
		screen,
		"Pick a class. It applies now if you just spawned, otherwise on your next spawn.  [B] close",
		14,
		theme.text,
		0,
		20
	)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0.12, 44)
	hint.Size = UDim2.fromOffset(900, 20)
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextTransparency = 0.3
	status = hint

	local grid = Instance.new("Frame")
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.Position = UDim2.new(0.5, 0, 0.12, 80)
	grid.Size = UDim2.fromOffset(960, 560)
	grid.BackgroundTransparency = 1
	grid.Parent = screen
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(228, 170)
	layout.CellPadding = UDim2.fromOffset(12, 12)
	layout.SortOrder = Enum.SortOrder.Name
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = grid

	local current = localPlayer:GetAttribute("Class")
	for className, loadout in Loadouts.Classes[faction] do
		local card = Instance.new("TextButton")
		card.Name = className
		card.Text = ""
		card.AutoButtonColor = true
		card.BackgroundColor3 = theme.panel
		card.BackgroundTransparency = 0.1
		card.Parent = grid
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = card
		local stroke = Instance.new("UIStroke")
		stroke.Color = theme.accent
		stroke.Thickness = if current == className then 3 else 1
		stroke.Transparency = if current == className then 0 else 0.6
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = card

		textLabel(card, string.upper(className), 18, theme.accent, 8, 22, true)
		textLabel(card, Loadouts.ClassBlurbs[className] or "", 12, theme.text, 30, 30)
		textLabel(card, "▸ " .. nameOf(loadout.Primary), 13, theme.text, 66, 18, true)
		textLabel(card, "▸ " .. nameOf(loadout.Secondary), 12, theme.text, 86, 16)
		textLabel(card, "▸ " .. nameOf(loadout.Grenade), 12, theme.text, 104, 16)
		textLabel(card, "◆ " .. nameOf(loadout.Ability), 12, theme.accent, 124, 16, true)
		if not Unlocks.isUnlocked(localPlayer, faction, className) then
			card.AutoButtonColor = false
			card.BackgroundTransparency = 0.5
			local lock = textLabel(
				card,
				`LOCKED · LEVEL {Unlocks.requiredLevel(faction, className)}`,
				13,
				Color3.fromRGB(255, 200, 80),
				146,
				18,
				true
			)
			lock.TextXAlignment = Enum.TextXAlignment.Right
		end

		card.Activated:Connect(function()
			local ok, success, message = pcall(function()
				return requestRemote:InvokeServer(className)
			end)
			if status then
				status.Text = if ok and success
					then `{className}: {message}`
					else `Could not select {className}: {if ok then message else "network error"}`
			end
			if ok and success then
				task.delay(0.6, close)
			end
		end)
	end
	setMouse(true)
end

function LoadoutMenuController:Start()
	requestRemote = Remotes.func(Remotes.Names.RequestLoadout)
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
end

return LoadoutMenuController
