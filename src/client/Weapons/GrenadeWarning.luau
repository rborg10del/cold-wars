--!strict
--[[
	GrenadeWarning (ModuleScript, StarterPlayerScripts.Client.Weapons.GrenadeWarning)
	Helper (not auto-loaded), driven by CombatFxController every frame.
	Shows a warning marker for each live thrown grenade whose blast could reach the
	local player (within explosion radius + Margin). On screen the marker sits on the
	grenade; off screen it is pinned to the screen edge in the grenade's direction.
	The ring fills as the fuse runs out. Pooled frames, no per-frame instance churn.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local GrenadeWarning = {}

local MARGIN = 5
local EDGE = 0.42 -- off-screen markers sit on an ellipse at this fraction of the screen
local SIZE = 44

export type Danger = { position: Vector3, radius: number, explodesAt: number, fuse: number }

local gui: ScreenGui? = nil
local pool: { Frame } = {}

local function marker(index: number): Frame
	local existing = pool[index]
	if existing then
		return existing
	end
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(SIZE, SIZE)
	frame.BackgroundColor3 = Color3.fromRGB(30, 10, 10)
	frame.BackgroundTransparency = 0.35
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Ring"
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(255, 90, 60)
	stroke.Parent = frame
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = "!"
	label.TextSize = 26
	label.TextColor3 = Color3.fromRGB(255, 200, 80)
	label.Parent = frame
	frame.Parent = gui
	pool[index] = frame
	return frame
end

function GrenadeWarning.update(dangers: { Danger })
	local camera = Workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not gui then
		local g = Instance.new("ScreenGui")
		g.Name = "GrenadeWarning"
		g.ResetOnSpawn = false
		g.IgnoreGuiInset = true
		g.DisplayOrder = 8
		g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		gui = g
	end
	local used = 0
	if camera and root then
		local viewport = camera.ViewportSize
		local center = viewport / 2
		local now = os.clock()
		for _, d in dangers do
			if (d.position - root.Position).Magnitude > d.radius + MARGIN then
				continue
			end
			used += 1
			local frame = marker(used)
			local screen, onScreen = camera:WorldToViewportPoint(d.position)
			local pos: Vector2
			if onScreen and screen.Z > 0 then
				pos = Vector2.new(screen.X, screen.Y)
			else
				-- direction in camera space; flip when behind
				local rel = camera.CFrame:PointToObjectSpace(d.position)
				local dir = Vector2.new(rel.X, -rel.Y)
				dir = if dir.Magnitude > 1e-3 then dir.Unit else Vector2.new(0, 1)
				pos = center + Vector2.new(dir.X * viewport.X * EDGE, dir.Y * viewport.Y * EDGE)
			end
			frame.Position = UDim2.fromOffset(pos.X, pos.Y)
			local left = math.clamp((d.explodesAt - now) / math.max(0.1, d.fuse), 0, 1)
			local ring = frame:FindFirstChild("Ring") :: UIStroke
			ring.Transparency = left * 0.6
			frame.Size = UDim2.fromOffset(SIZE * (1.25 - 0.25 * left), SIZE * (1.25 - 0.25 * left))
			frame.Visible = true
		end
	end
	for i = used + 1, #pool do
		pool[i].Visible = false
	end
end

return GrenadeWarning
