--!strict
--[[
	CompassController (ModuleScript, StarterPlayerScripts.Client.Controllers.CompassController)

	Compass strip under the match HUD's top strip: N/E/S/W and 15° ticks scroll
	with the camera yaw, and every active objective (ReplicatedStorage.Match.Objectives,
	attributes Id/Position/Active) shows as a letter at its bearing, clamped to
	the strip edges when behind you. Updates at 30 Hz. Hidden during cinematics
	and the title screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local CompassController = {
	Priority = 52,
}

local WIDTH = 420
local HEIGHT = 26
local TOP = 118 -- px from the top, below HudController's top strip
local SPAN = math.rad(100) -- field of the strip, edge to edge
local UPDATE_INTERVAL = 1 / 30

local strip: Frame
local marks: { { label: TextLabel, yaw: number } } = {}
local objectiveLabels: { [Instance]: TextLabel } = {}

local function makeLabel(text: string, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromOffset(28, HEIGHT)
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.6
	l.Text = text
	l.Parent = strip
	return l
end

-- Bearing difference in (-pi, pi].
local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function place(l: TextLabel, delta: number, clampToEdge: boolean): boolean
	local x = delta / SPAN + 0.5
	if x < 0 or x > 1 then
		if not clampToEdge then
			return false
		end
		x = math.clamp(x, 0.02, 0.98)
	end
	l.Position = UDim2.new(x, 0, 0.5, 0)
	return true
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "Compass"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.Parent = player:WaitForChild("PlayerGui")

	strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.AnchorPoint = Vector2.new(0.5, 0)
	strip.Position = UDim2.new(0.5, 0, 0, TOP)
	strip.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	strip.BackgroundColor3 = Color3.new(0, 0, 0)
	strip.BackgroundTransparency = 0.7
	strip.ClipsDescendants = true
	strip.Parent = screen
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0),
		NumberSequenceKeypoint.new(0.85, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = strip
	local center = Instance.new("Frame")
	center.AnchorPoint = Vector2.new(0.5, 0)
	center.Position = UDim2.fromScale(0.5, 0)
	center.Size = UDim2.new(0, 2, 0.3, 0)
	center.BackgroundColor3 = Color3.new(1, 1, 1)
	center.BorderSizePixel = 0
	center.Parent = strip

	-- Roblox yaw 0 looks toward -Z; call -Z "N".
	local names = { [0] = "N", [45] = "NW", [90] = "W", [135] = "SW", [180] = "S", [225] = "SE", [270] = "E", [315] = "NE" }
	for degrees = 0, 345, 15 do
		local name = names[degrees]
		local l = if name
			then makeLabel(name, if #name == 1 then 16 else 12, Color3.fromRGB(235, 240, 245))
			else makeLabel("·", 14, Color3.fromRGB(160, 170, 180))
		table.insert(marks, { label = l, yaw = math.rad(degrees) })
	end
	return screen
end

local function objectiveColor(state: Instance): Color3
	if state:GetAttribute("Contested") then
		return Color3.fromRGB(255, 200, 40)
	end
	return Color3.fromRGB(255, 230, 120)
end

function CompassController:Start()
	local screen = build()
	local match = ReplicatedStorage:WaitForChild("Match", 30)
	local camera = Loader.get("CameraController")
	local title = Loader.get("TitleController")
	local cinematic = Loader.get("CinematicController")
	local last = 0

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now - last < UPDATE_INTERVAL then
			return
		end
		last = now
		local hidden = title:IsActive() or cinematic:IsPlaying()
		screen.Enabled = not hidden
		if hidden then
			return
		end

		local yaw = camera:GetLook()
		for _, mark in marks do
			mark.label.Visible = place(mark.label, wrap(mark.yaw - yaw) * -1, false)
		end

		local folder = match and match:FindFirstChild("Objectives")
		local seen: { [Instance]: boolean } = {}
		local eye = workspace.CurrentCamera.CFrame.Position
		if folder then
			for _, state in folder:GetChildren() do
				local position = state:GetAttribute("Position")
				if state:GetAttribute("Active") == true and typeof(position) == "Vector3" then
					seen[state] = true
					local l: TextLabel = objectiveLabels[state] or (function()
						local created = makeLabel(tostring(state:GetAttribute("Id") or "?"), 18, objectiveColor(state))
						created.Font = Enum.Font.GothamBlack
						created.ZIndex = 2
						objectiveLabels[state] = created
						return created
					end)()
					l.TextColor3 = objectiveColor(state)
					local offset = position - eye
					local bearing = math.atan2(-offset.X, -offset.Z) -- same convention as camera yaw
					place(l, wrap(bearing - yaw) * -1, true)
				end
			end
		end
		for state, l in objectiveLabels do
			if not seen[state] then
				l:Destroy()
				objectiveLabels[state] = nil
			end
		end
	end)
end

return CompassController
