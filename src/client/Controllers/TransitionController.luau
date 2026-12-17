--!strict
--[[
	TransitionController (ModuleScript, StarterPlayerScripts.Client.Controllers.TransitionController)

	Stage-to-stage cinematics for Invasion (tunables in Shared/Config/CinematicConfig):

	- Breach: when the server sends Notify("StageWon", { NextTitle, NextSubtitle, NextMap })
	  the camera rushes down a code-built tissue tunnel (far away from the maps), the
	  destination title shows, and the camera punches through a glowing membrane into a
	  white flash that holds until the next stage's StageIntro begins (the new map is loaded).
	- Flyover: on every StageIntro the camera sweeps from high above the attackers' side
	  over the first active objective and settles into first person. Any key/click skips it.

	Both respect the "StageCinematics" setting and step aside for the title screen and
	the host-defeat cinematic. Purely cosmetic: nothing here talks to the server.

	API:
		TransitionController:IsPlaying(): boolean
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loader = require(Shared.Util.Loader)
local Remotes = require(Shared.Net.Remotes)
local AmbienceConfig = require(Shared.Config.AmbienceConfig)
local CinematicConfig = require(Shared.Config.CinematicConfig)
local GameConfig = require(Shared.Config.GameConfig)

local player = Players.LocalPlayer

local TransitionController = {
	Priority = 60,
}

local playing = false
local breachToken = 0
local flash: Frame? = nil -- white frame held between the breach and the next stage

local function enabled(): boolean
	local settings = Loader.get("SettingsController")
	return settings:Get("StageCinematics") ~= false
end

local function otherCinematicActive(): boolean
	local title = Loader.get("TitleController")
	local host = Loader.get("CinematicController")
	return title:IsActive() or host:IsPlaying()
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function overlay(name: string): (ScreenGui, Frame, Frame, TextLabel, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4 -- below the HUD banner
	local bars = {}
	for i, anchor in { 0, 1 } do
		local bar = Instance.new("Frame")
		bar.Name = if i == 1 then "TopBar" else "BottomBar"
		bar.AnchorPoint = Vector2.new(0, anchor)
		bar.Position = UDim2.fromScale(0, anchor)
		bar.Size = UDim2.new(1, 0, 0, 0)
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Parent = gui
		bars[i] = bar
	end
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0.5, 1)
	title.Position = UDim2.new(0.5, 0, 1, -36)
	title.Size = UDim2.new(1, 0, 0, 40)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 34
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.4
	title.TextTransparency = 1
	title.ZIndex = 2
	title.Parent = gui
	local subtitle = title:Clone()
	subtitle.Name = "Subtitle"
	subtitle.Position = UDim2.new(0.5, 0, 1, -12)
	subtitle.Size = UDim2.new(1, 0, 0, 22)
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.TextSize = 18
	subtitle.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui, bars[1], bars[2], title, subtitle
end

local function showBars(top: Frame, bottom: Frame, show: boolean)
	local size = UDim2.new(1, 0, if show then 0.11 else 0, 0)
	for _, bar in { top, bottom } do
		TweenService:Create(bar, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = size }):Play()
	end
end

local function newPart(parent: Instance, props: { [string]: any }): BasePart
	local part = Instance.new(props.ClassName or "Part") :: BasePart
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		if key ~= "ClassName" then
			(part :: any)[key] = value
		end
	end
	part.Parent = parent
	return part
end

-- Tunnel along -Z from `origin`: rings of wall plates with glowing veins and pulsing
-- constrictions, ending in a membrane disk. Returns the membrane's distance from origin.
local function buildTunnel(parent: Instance, origin: Vector3, wall: Color3, vein: Color3, membraneColor: Color3): (number, { BasePart })
	local cfg = CinematicConfig.Breach
	local rng = Random.new(7)
	local rings = math.floor(cfg.Length / cfg.RingSpacing)
	local segments = cfg.RingSegments
	local chord = 2 * cfg.Radius * math.sin(math.pi / segments) + 1.5
	local pulsers: { BasePart } = {}
	for r = 0, rings do
		local z = -r * cfg.RingSpacing
		local squeeze = 1 - 0.18 * math.abs(math.sin(r * 0.37)) -- folds narrow the tube in places
		local radius = cfg.Radius * squeeze
		local twist = r * 0.06
		for s = 0, segments - 1 do
			local a = s / segments * math.pi * 2 + twist
			local dir = Vector3.new(math.cos(a), math.sin(a), 0)
			local center = origin + Vector3.new(0, 0, z) + dir * (radius + 2)
			local shade = rng:NextNumber(-0.08, 0.08)
			newPart(parent, {
				Name = "Wall",
				Size = Vector3.new(chord, 4, cfg.RingSpacing + 1),
				CFrame = CFrame.fromMatrix(center, dir:Cross(Vector3.zAxis), dir),
				Color = wall:Lerp(if shade > 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.abs(shade)),
				Material = Enum.Material.SmoothPlastic,
			})
		end
		if r % 3 == 0 then
			local a = rng:NextNumber(0, math.pi * 2)
			local dir = Vector3.new(math.cos(a), math.sin(a), 0)
			local strip = newPart(parent, {
				Name = "Vein",
				Size = Vector3.new(0.8, 0.6, cfg.RingSpacing * 3),
				CFrame = CFrame.fromMatrix(origin + Vector3.new(0, 0, z - cfg.RingSpacing) + dir * (radius - 0.2), dir:Cross(Vector3.zAxis), dir),
				Color = vein,
				Material = Enum.Material.Neon,
			})
			table.insert(pulsers, strip)
		end
	end
	local finish = rings * cfg.RingSpacing
	local membrane = newPart(parent, {
		Name = "Membrane",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, cfg.Radius * 2 + 6, cfg.Radius * 2 + 6),
		CFrame = CFrame.new(origin + Vector3.new(0, 0, -finish)) * CFrame.Angles(0, math.rad(90), 0),
		Color = membraneColor,
		Material = Enum.Material.Neon,
		Transparency = 0.15,
	})
	local light = Instance.new("PointLight")
	light.Color = membraneColor
	light.Range = 60
	light.Brightness = 4
	light.Parent = membrane
	return finish, pulsers
end

local function setFov(fov: number)
	workspace.CurrentCamera.FieldOfView = fov
end

local function playBreach(payload: any)
	if playing or not CinematicConfig.Breach.Enabled or not enabled() or otherCinematicActive() then
		return
	end
	playing = true
	breachToken += 1
	local token = breachToken
	local cfg = CinematicConfig.Breach
	local cameraController = Loader.get("CameraController")
	local camera = workspace.CurrentCamera
	local mapName = if type(payload.NextMap) == "string" then payload.NextMap else ""
	local ambience = AmbienceConfig.get(mapName)
	local colors = cfg.Colors[mapName]
		or { Wall = ambience.VeinColor:Lerp(Color3.new(1, 1, 1), 0.35), Vein = ambience.VeinColor, Membrane = ambience.VeinColor:Lerp(Color3.new(1, 1, 1), 0.5) }

	local gui, top, bottom, title, subtitle = overlay("BreachCinematic")
	local fade = Instance.new("Frame")
	fade.Name = "Fade"
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.ZIndex = 3
	fade.Parent = gui

	TweenService:Create(fade, TweenInfo.new(0.4), { BackgroundTransparency = 0 }):Play()
	task.wait(0.45)

	local scene = Instance.new("Folder")
	scene.Name = "BreachScene"
	scene.Parent = workspace
	local origin = cfg.SceneOrigin
	local finish, pulsers = buildTunnel(scene, origin, colors.Wall, colors.Vein, colors.Membrane)
	local headlamp = newPart(scene, { Name = "Headlamp", Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(origin) })
	local lamp = Instance.new("PointLight")
	lamp.Range = 40
	lamp.Brightness = 2.5
	lamp.Color = colors.Wall:Lerp(Color3.new(1, 1, 1), 0.6)
	lamp.Parent = headlamp
	local streaks = Instance.new("ParticleEmitter")
	streaks.Rate = 60
	streaks.Lifetime = NumberRange.new(0.4, 0.8)
	streaks.Speed = NumberRange.new(0)
	streaks.Size = NumberSequence.new(0.25)
	streaks.Color = ColorSequence.new(colors.Vein)
	streaks.LightEmission = 1
	streaks.Transparency = NumberSequence.new(0.3, 1)
	streaks.Shape = Enum.ParticleEmitterShape.Cylinder
	streaks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	streaks.Parent = headlamp

	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "BreachTint"
	tint.TintColor = colors.Wall:Lerp(Color3.new(1, 1, 1), 0.7)
	tint.Contrast = 0.1
	tint.Parent = Lighting

	cameraController:SetCinematic(true)
	local previousFov = camera.FieldOfView
	showBars(top, bottom, true)
	TweenService:Create(fade, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	Loader.get("SoundController"):Play("StageTransition")

	-- Travel time: the transition phase minus the fades, so the membrane is hit just before the next stage.
	local travel = math.max(2.5, GameConfig.StageTransitionTime - 1.2)
	-- Distance covered by linear speed ramp StartSpeed -> EndSpeed over `travel`; scale to reach the membrane.
	local natural = (cfg.StartSpeed + cfg.EndSpeed) / 2 * travel
	local scale = math.min(1, (finish - 4) / natural)
	local start = os.clock()
	local titled = false
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.min((os.clock() - start) / travel, 1)
		local elapsed = t * travel
		local distance = (cfg.StartSpeed * elapsed + (cfg.EndSpeed - cfg.StartSpeed) * elapsed * t / 2) * scale
		local sway = Vector3.new(math.sin(elapsed * 1.7) * cfg.Wobble, math.cos(elapsed * 1.3) * cfg.Wobble * 0.6, 0)
		local position = origin + Vector3.new(0, 0, -distance) + sway * (1 - t * 0.6)
		local roll = math.rad(cfg.RollDegrees) * smooth(t) + math.sin(elapsed * 2.1) * math.rad(3)
		camera.CFrame = CFrame.lookAt(position, position + Vector3.new(sway.X * 0.05, sway.Y * 0.05, -10)) * CFrame.Angles(0, 0, roll)
		setFov(cfg.FovStart + (cfg.FovEnd - cfg.FovStart) * t * t)
		headlamp.CFrame = CFrame.new(position + Vector3.new(0, 0, -6)) * CFrame.Angles(math.rad(90), 0, 0)
		local beat = 0.5 + 0.5 * math.sin(elapsed * 7)
		for i, strip in pulsers do
			strip.Transparency = 0.15 + 0.5 * (0.5 + 0.5 * math.sin(elapsed * 9 - i * 0.6)) * beat
		end
		if not titled and elapsed >= cfg.TitleDelay then
			titled = true
			title.Text = `BREACHING ▸ {string.upper(tostring(payload.NextTitle or "NEXT STAGE"))}`
			subtitle.Text = tostring(payload.NextSubtitle or "")
			for _, label in { title, subtitle } do
				TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
			end
		end
	end)

	task.wait(travel)
	connection:Disconnect()

	-- Punch through: white flash that holds until the next stage has loaded.
	local white = Instance.new("Frame")
	white.Name = "Flash"
	white.Size = UDim2.fromScale(1, 1)
	white.BackgroundColor3 = Color3.new(1, 1, 1)
	white.BackgroundTransparency = 1
	white.BorderSizePixel = 0
	white.ZIndex = 4
	white.Parent = gui
	TweenService:Create(white, TweenInfo.new(cfg.FlashTime), { BackgroundTransparency = 0 }):Play()
	task.wait(cfg.FlashTime)

	scene:Destroy()
	tint:Destroy()
	setFov(previousFov)
	cameraController:SetCinematic(false)
	if token == breachToken then
		flash = white
	end
	playing = false

	-- Safety: never leave the screen white.
	task.delay(cfg.MaxHold, function()
		if flash == white then
			flash = nil
			TweenService:Create(white, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
			task.delay(0.5, function()
				gui:Destroy()
			end)
		end
	end)
	-- Released by the next StageIntro (see releaseFlash); the gui goes with it.
	white:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
		if white.BackgroundTransparency >= 1 and flash ~= white then
			task.delay(0.1, function()
				if gui.Parent then
					gui:Destroy()
				end
			end)
		end
	end)
end

local function releaseFlash()
	local white = flash
	if white then
		flash = nil
		TweenService:Create(white, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	end
end

local function introFocus(): Vector3?
	local map = workspace:FindFirstChild("Map")
	local focus = map and map:GetAttribute("Focus")
	return if typeof(focus) == "Vector3" then focus else nil
end

local function playFlyover()
	local cfg = CinematicConfig.Flyover
	if playing or not cfg.Enabled or not enabled() or otherCinematicActive() then
		releaseFlash()
		return
	end
	local match = ReplicatedStorage:WaitForChild("Match")
	local introEnds = tonumber(match:GetAttribute("PhaseEndsAt")) or 0
	local duration = math.min(cfg.MaxDuration, GameConfig.StageIntroTime - 0.8)
	if duration < 1.5 then
		releaseFlash()
		return
	end

	-- Wait (briefly) for the respawn so the flight can end at the player's eyes.
	local deadline = os.clock() + 1.5
	local root: BasePart? = nil
	while os.clock() < deadline do
		local character = player.Character
		root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and root:IsDescendantOf(workspace) then
			break
		end
		task.wait(0.1)
	end
	local target = introFocus()
	if not root or not target or match:GetAttribute("Phase") ~= "StageIntro" then
		releaseFlash()
		return
	end
	local rootPart = root :: BasePart
	local focus = target :: Vector3

	playing = true
	local cameraController = Loader.get("CameraController")
	local camera = workspace.CurrentCamera
	local gui, top, bottom, title, subtitle = overlay("StageFlyover")
	title.Text = tostring(match:GetAttribute("StageTitle") or "")
	subtitle.Text = tostring(match:GetAttribute("StageSubtitle") or "")
	cameraController:SetCinematic(true)
	showBars(top, bottom, true)
	for _, label in { title, subtitle } do
		TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	end
	releaseFlash()

	-- Attackers always come from +Z on stage maps (see docs/MAPS.md).
	local k0 = CFrame.lookAt(focus + Vector3.new(0, cfg.StartHeight, cfg.StartBack), focus)
	local midPos = focus + Vector3.new(cfg.MidSide, cfg.MidHeight, cfg.StartBack * 0.25)
	local k1 = CFrame.lookAt(midPos, focus + Vector3.new(0, 0, -cfg.StartBack * 0.4))

	local skipped = false
	local skipConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Keyboard or kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.Gamepad1 then
			skipped = true
		end
	end)

	local start = os.clock()
	local flight = duration - cfg.SettleTime
	local done = false
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		local eye = CFrame.lookAt(
			rootPart.Position + Vector3.new(0, 1.6, 0),
			rootPart.Position + Vector3.new(0, 1.6, 0) + rootPart.CFrame.LookVector
		)
		local cf
		if t < flight then
			local u = t / flight
			cf = if u < 0.55 then k0:Lerp(k1, smooth(u / 0.55)) else k1:Lerp(k1:Lerp(eye, 0.35), smooth((u - 0.55) / 0.45))
		else
			local from = k1:Lerp(eye, 0.35)
			cf = from:Lerp(eye, smooth((t - flight) / cfg.SettleTime))
		end
		camera.CFrame = cf
		if t >= duration or skipped or match:GetAttribute("Phase") ~= "StageIntro" or not rootPart:IsDescendantOf(workspace) or (introEnds > 0 and workspace:GetServerTimeNow() >= introEnds) then
			done = true
		end
	end)
	while not done do
		task.wait()
	end
	connection:Disconnect()
	skipConn:Disconnect()
	cameraController:SetCinematic(false)
	showBars(top, bottom, false)
	for _, label in { title, subtitle } do
		TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end
	task.delay(0.6, function()
		gui:Destroy()
	end)
	playing = false
end

function TransitionController:IsPlaying(): boolean
	return playing
end

function TransitionController:Init() end

function TransitionController:Start()
	Remotes.event(Remotes.Names.Notify).OnClientEvent:Connect(function(kind: string, payload: any)
		if kind == "StageWon" and type(payload) == "table" and payload.NextTitle then
			task.spawn(playBreach, payload)
		end
	end)
	local match = ReplicatedStorage:WaitForChild("Match")
	match:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = match:GetAttribute("Phase")
		if phase == "StageIntro" then
			task.spawn(playFlyover)
		elseif phase ~= "StageTransition" then
			releaseFlash()
		end
	end)
end

return TransitionController
