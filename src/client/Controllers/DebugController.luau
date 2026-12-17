--!strict
--[[
	DebugController (ModuleScript, StarterPlayerScripts.Client.Controllers.DebugController)

	F4 test panel, only for players the server marks with "DebugAdmin"
	(Studio, or the place owner). Buttons send DebugCommand to DebugService:
	skip phase, choose the next mode, spawn enemy/ally bots, clear bots,
	+1000 XP, respawn, progress challenges.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Loader = require(Shared.Util.Loader)
local Remotes = require(Shared.Net.Remotes)

local player = Players.LocalPlayer

local DebugController = {
	Priority = 95,
}

local panel: ScrollingFrame? = nil

local function send(command: string, arg: any?)
	Remotes.event(Remotes.Names.DebugCommand):FireServer(command, arg)
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "DebugPanel"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 30
	screen.Parent = player:WaitForChild("PlayerGui")

	-- scrolls when the button list is taller than the screen
	local frame = Instance.new("ScrollingFrame")
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Position = UDim2.new(0, 12, 0.5, 0)
	frame.Size = UDim2.new(0, 232, 0.9, 0)
	frame.CanvasSize = UDim2.new()
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	frame.ScrollBarThickness = 4
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
	frame.BackgroundTransparency = 0.1
	frame.Visible = false
	frame.Parent = screen
	Instance.new("UICorner").Parent = frame
	local padding = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(padding :: any)[side] = UDim.new(0, 8)
	end
	padding.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame

	local order = 0
	local function button(text: string, color: Color3, onClick: () -> ())
		order += 1
		local b = Instance.new("TextButton")
		b.LayoutOrder = order
		b.Size = UDim2.new(1, 0, 0, 26)
		b.BackgroundColor3 = color
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 13
		b.Text = text
		b.Parent = frame
		Instance.new("UICorner").Parent = b
		b.Activated:Connect(onClick)
	end
	local function header(text: string)
		order += 1
		local l = Instance.new("TextLabel")
		l.LayoutOrder = order
		l.Size = UDim2.new(1, 0, 0, 18)
		l.BackgroundTransparency = 1
		l.TextColor3 = Color3.fromRGB(160, 170, 185)
		l.Font = Enum.Font.GothamBlack
		l.TextSize = 12
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = text
		l.Parent = frame
	end

	local blue = Color3.fromRGB(40, 70, 120)
	local grey = Color3.fromRGB(45, 50, 62)
	header("DEBUG (F4)")
	button("Skip phase / timer", blue, function()
		send("SkipPhase")
	end)
	header("NEXT MODE")
	local seen: { [string]: boolean } = {}
	for _, mode in GameConfig.ModeRotation do
		if not seen[mode] then
			seen[mode] = true
			button(mode, grey, function()
				send("NextMode", mode)
			end)
		end
	end
	header("BOTS")
	button("Spawn 4 enemies", Color3.fromRGB(120, 40, 50), function()
		send("SpawnEnemies")
	end)
	button("Spawn 4 allies", Color3.fromRGB(40, 100, 60), function()
		send("SpawnAllies")
	end)
	button("Clear all bots", grey, function()
		send("ClearBots")
	end)
	header("PLAYER")
	button("+1000 XP", grey, function()
		send("AddXp")
	end)
	button("Respawn", grey, function()
		send("Respawn")
	end)
	button("Progress challenges", grey, function()
		send("ProgressChallenges")
	end)
	-- Weapons thread (cross-area edit noted in PROJECT_STATE)
	header("COMBAT")
	button("Refill ammo", grey, function()
		send("RefillAmmo")
	end)
	button("Full ultimate", grey, function()
		send("FullUltimate")
	end)
	button("Reset ability cooldown", grey, function()
		send("ResetAbility")
	end)
	button("Spawn 1 enemy close", Color3.fromRGB(120, 40, 50), function()
		send("SpawnDummyEnemy")
	end)
	for _, tier in { "Recruit", "Regular", "Veteran", "Elite" } do
		button(`Bot tier: {tier}`, grey, function()
			send("BotTier", tier)
		end)
	end
	panel = frame
end

function DebugController:Start()
	local built = false
	local function enable()
		if built or player:GetAttribute("DebugAdmin") ~= true then
			return
		end
		built = true
		build()
		ContextActionService:BindAction("ColdWarsDebug", function(_, state)
			if state == Enum.UserInputState.Begin and panel then
				panel.Visible = not panel.Visible
				Loader.get("CameraController"):SetMouseUnlocked("Debug", panel.Visible)
			end
			return Enum.ContextActionResult.Pass
		end, false, Enum.KeyCode.F4)
	end
	enable()
	player:GetAttributeChangedSignal("DebugAdmin"):Connect(enable)
end

return DebugController
