--!strict
--[[
	TitleController (ModuleScript, StarterPlayerScripts.Client.Controllers.TitleController)

	Title screen shown once per session when the player joins: the camera
	slowly orbits the loaded map while "COLD WARS" pulses with the host's
	heartbeat. DEPLOY (button, Enter, Space or a gamepad A press) fades it out
	and hands the camera back. Movement is frozen while it is up.
	Tunables: GameConfig.TitleScreen (skipped in Studio by default).
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Loader = require(Shared.Util.Loader)
local TeamConfig = require(Shared.Config.TeamConfig)

local player = Players.LocalPlayer
local T = GameConfig.TitleScreen

local TitleController = {
	Priority = 80,
}

local active = false

function TitleController:IsActive(): boolean
	return active
end

local function mapCenter(): Vector3
	local map = workspace:FindFirstChild("Map")
	if not map then
		return Vector3.new(0, 10, 0)
	end
	local sum, n = Vector3.zero, 0
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide then
			sum += d.Position
			n += 1
			if n >= 400 then
				break
			end
		end
	end
	if n == 0 then
		return Vector3.new(0, 10, 0)
	end
	-- Look at the floor level: tall walls/roofs (the artery lobby) would lift the orbit outside.
	local average = sum / n
	return Vector3.new(average.X, math.min(average.Y, 10), average.Z)
end

local function teamBlurb(parent: Instance, team: string, xScale: number, text: string)
	local def = (TeamConfig.Teams :: any)[team]
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.fromScale(xScale, 0.58)
	frame.Size = UDim2.fromOffset(300, 90)
	frame.BackgroundTransparency = 1
	frame.Parent = parent
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 30)
	name.Font = Enum.Font.GothamBlack
	name.TextSize = 24
	name.TextColor3 = if def then def.Accent else Color3.new(1, 1, 1)
	name.Text = string.upper(if def and def.DisplayName then def.DisplayName else team)
	name.Parent = frame
	local body = Instance.new("TextLabel")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(0, 32)
	body.Size = UDim2.new(1, 0, 0, 56)
	body.Font = Enum.Font.Gotham
	body.TextSize = 15
	body.TextWrapped = true
	body.TextColor3 = Color3.fromRGB(220, 225, 232)
	body.Text = text
	body.Parent = frame
end

local function show()
	active = true
	local camera = Loader.get("CameraController")
	local movement = Loader.get("MovementController")
	camera:SetCinematic(true)
	movement:SetSpeedMultiplier("Title", 0)

	local screen = Instance.new("ScreenGui")
	screen.Name = "Title"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 50
	screen.Parent = player:WaitForChild("PlayerGui")

	local shade = Instance.new("Frame")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.fromRGB(10, 4, 8)
	shade.BackgroundTransparency = 0.45
	shade.BorderSizePixel = 0
	shade.Parent = screen
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(1, 0),
	})
	gradient.Parent = shade

	local title = Instance.new("TextLabel")
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.3)
	title.Size = UDim2.fromScale(0.8, 0.16)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 240, 240)
	title.Text = "COLD WARS"
	title.Parent = screen
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Color3.fromRGB(200, 30, 50)
	titleStroke.Thickness = 3
	titleStroke.Parent = title
	local titleScale = Instance.new("UIScale")
	titleScale.Parent = title

	local tagline = Instance.new("TextLabel")
	tagline.AnchorPoint = Vector2.new(0.5, 0)
	tagline.Position = UDim2.fromScale(0.5, 0.4)
	tagline.Size = UDim2.new(0.8, 0, 0, 28)
	tagline.BackgroundTransparency = 1
	tagline.Font = Enum.Font.GothamBold
	tagline.TextSize = 20
	tagline.TextColor3 = Color3.fromRGB(230, 200, 205)
	tagline.Text = "THE WAR INSIDE THE HUMAN BODY"
	tagline.Parent = screen

	teamBlurb(screen, "Immune", 0.32, "White blood cells. Hold every organ and keep the host alive.")
	teamBlurb(screen, "Pathogen", 0.68, "Viruses and bacteria. Breach the skin and push to the brain.")

	local deploy = Instance.new("TextButton")
	deploy.AnchorPoint = Vector2.new(0.5, 0)
	deploy.Position = UDim2.fromScale(0.5, 0.78)
	deploy.Size = UDim2.fromOffset(240, 56)
	deploy.BackgroundColor3 = Color3.fromRGB(200, 30, 50)
	deploy.Font = Enum.Font.GothamBlack
	deploy.TextSize = 24
	deploy.TextColor3 = Color3.new(1, 1, 1)
	deploy.Text = "DEPLOY"
	deploy.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = deploy

	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Size = UDim2.new(0.8, 0, 0, 20)
	hint.Position = UDim2.new(0.5, 0, 0.78, 64)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 14
	hint.TextColor3 = Color3.fromRGB(190, 190, 200)
	hint.Text = "Enter / Space to deploy  ·  M team  ·  P settings  ·  Tab scoreboard"
	hint.Parent = screen

	local center = mapCenter()
	local angle = 0
	local orbit = RunService.RenderStepped:Connect(function(dt: number)
		angle += dt * T.OrbitSpeed
		local cam = workspace.CurrentCamera
		cam.CameraType = Enum.CameraType.Scriptable
		local eye = center + Vector3.new(math.cos(angle) * T.OrbitRadius, T.OrbitHeight, math.sin(angle) * T.OrbitRadius)
		cam.CFrame = CFrame.lookAt(eye, center)
		local beat = Loader.get("AmbienceController"):GetHeartbeat()
		titleScale.Scale = 1 + beat * 0.035
		titleStroke.Transparency = 0.5 - beat * 0.5
	end)

	local closing = false
	local function close()
		if closing then
			return
		end
		closing = true
		ContextActionService:UnbindAction("ColdWarsTitleDeploy")
		local info = TweenInfo.new(T.FadeTime)
		for _, d in screen:GetDescendants() do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				TweenService:Create(d, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
			elseif d:IsA("UIStroke") then
				TweenService:Create(d, info, { Transparency = 1 }):Play()
			end
		end
		TweenService:Create(shade, info, { BackgroundTransparency = 1 }):Play()
		task.delay(T.FadeTime * 0.5, function()
			orbit:Disconnect()
			camera:SetCinematic(false)
			movement:SetSpeedMultiplier("Title", nil)
			active = false
		end)
		task.delay(T.FadeTime, function()
			screen:Destroy()
		end)
	end
	deploy.Activated:Connect(close)
	ContextActionService:BindActionAtPriority("ColdWarsTitleDeploy", function(_, state)
		if state == Enum.UserInputState.Begin then
			close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.Return, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
end

function TitleController:Start()
	if not T.Enabled or (RunService:IsStudio() and not T.InStudio) then
		return
	end
	task.spawn(show)
end

return TitleController
