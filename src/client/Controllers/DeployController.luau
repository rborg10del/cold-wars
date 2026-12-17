--!strict
--[[
	DeployController (ModuleScript, StarterPlayerScripts.Client.Controllers.DeployController)

	Client side of joining / leaving the fight (server: DeployService). Shows one line at the
	bottom of the screen:
	  in the lobby while a match runs : "MATCH IN PROGRESS · step on a JOIN pad to fight"
	  in the lobby phase              : "Step on a JOIN pad to be ready for the next match"
	  fighting                        : "L · back to the lobby"
	Key L fires ReturnToLobby.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)

local DeployController = { Priority = 120 }

local player = Players.LocalPlayer
local label: TextLabel? = nil

local function refresh()
	local text = label
	if not text then
		return
	end
	local match = ReplicatedStorage:FindFirstChild("Match")
	local phase = match and match:GetAttribute("Phase") or "Lobby"
	local deployed = player:GetAttribute("Deployed") == true
	if phase == "Lobby" then
		text.Text = if deployed
			then "READY · you join when the match starts · L to cancel"
			else "Step on a JOIN pad to be ready for the next match"
	elseif deployed then
		text.Text = "L · back to the lobby"
	else
		text.Text = "MATCH IN PROGRESS · step on a JOIN pad to fight"
	end
end

function DeployController:Init() end

function DeployController:Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DeployHint"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0.5, 1)
	text.Position = UDim2.new(0.5, 0, 1, -8)
	text.Size = UDim2.new(0, 520, 0, 22)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 15
	text.TextColor3 = Color3.fromRGB(235, 240, 250)
	text.TextStrokeTransparency = 0.4
	text.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	label = text

	local returnRemote = Remotes.event(Remotes.Names.ReturnToLobby)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.L then
			returnRemote:FireServer()
		end
	end)
	player:GetAttributeChangedSignal("Deployed"):Connect(refresh)
	local match = ReplicatedStorage:WaitForChild("Match")
	match:GetAttributeChangedSignal("Phase"):Connect(refresh)
	refresh()
end

return DeployController
