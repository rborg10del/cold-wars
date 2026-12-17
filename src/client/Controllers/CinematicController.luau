--!strict
--[[
	CinematicController (ModuleScript, StarterPlayerScripts.Client.Controllers.CinematicController)

	The final-defeat cinematic ("the host has fallen"), played on every client
	when the Pathogens destroy the last stage's core (Notify "MatchEnd" with
	payload.Cinematic = true). Everything is built locally, far from the map, so
	nothing replicates and physics runs on this client only.

	Beats (≈9 s):
	 0.0  fade to black
	 0.7  cut: a giant classic Roblox human stands under a spotlight, swaying,
	      vitals monitor reads a rising heart rate
	 3.0  sickly tint, cough shakes, heart rate spikes
	 4.6  eyes pop into X shapes, monitor FLATLINE
	 5.2  collapses into a physics ragdoll (BallSocket joints), camera follows
	 8.2  fade out; HUD then shows VICTORY / DEFEAT
	 9.0  restore gameplay camera

	API:
		CinematicController:PlayHostDefeat(): number  -- returns duration (seconds)
		CinematicController.Duration
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local CinematicController = {
	Priority = 45,
	Duration = 9,
}

local SCENE_ORIGIN = Vector3.new(0, 6000, 0)
local SCALE = 3

local playing = false

local function newPart(parent: Instance, props: { [string]: any }): BasePart
	local part = Instance.new(props.ClassName or "Part") :: BasePart
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		if key ~= "ClassName" then
			(part :: any)[key] = value
		end
	end
	part.Parent = parent
	return part
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

local function socket(a: BasePart, b: BasePart, aOffset: Vector3, bOffset: Vector3, cone: number)
	local att0 = Instance.new("Attachment")
	att0.Position = aOffset
	att0.Parent = a
	local att1 = Instance.new("Attachment")
	att1.Position = bOffset
	att1.Parent = b
	local joint = Instance.new("BallSocketConstraint")
	joint.Attachment0 = att0
	joint.Attachment1 = att1
	joint.LimitsEnabled = true
	joint.UpperAngle = cone
	joint.TwistLimitsEnabled = true
	joint.TwistLowerAngle = -30
	joint.TwistUpperAngle = 30
	joint.Parent = a
end

type Host = {
	model: Model,
	parts: { BasePart },
	torso: BasePart,
	head: BasePart,
	eyes: { BasePart },
	mouth: BasePart,
	baseCFrames: { [BasePart]: CFrame },
}

-- A classic blocky Roblox human (yellow head/arms, blue torso, green legs), SCALE× size.
local function buildHost(parent: Instance, feet: Vector3): Host
	local model = Instance.new("Model")
	model.Name = "Host"
	model.Parent = parent
	local s = SCALE
	local yellow = Color3.fromRGB(245, 205, 48)
	local blue = Color3.fromRGB(13, 105, 172)
	local green = Color3.fromRGB(40, 127, 71)

	local hipY = feet.Y + 2 * s
	local torso = newPart(model, { Name = "Torso", Size = Vector3.new(2, 2, 1) * s, CFrame = CFrame.new(feet.X, hipY + 1 * s, feet.Z), Color = blue })
	local head = newPart(model, { Name = "Head", Size = Vector3.new(1.25, 1.2, 1.2) * s, CFrame = torso.CFrame * CFrame.new(0, 1.6 * s, 0), Color = yellow })
	local leftArm = newPart(model, { Name = "LeftArm", Size = Vector3.new(1, 2, 1) * s, CFrame = torso.CFrame * CFrame.new(-1.5 * s, 0, 0), Color = yellow })
	local rightArm = newPart(model, { Name = "RightArm", Size = Vector3.new(1, 2, 1) * s, CFrame = torso.CFrame * CFrame.new(1.5 * s, 0, 0), Color = yellow })
	local leftLeg = newPart(model, { Name = "LeftLeg", Size = Vector3.new(1, 2, 1) * s, CFrame = torso.CFrame * CFrame.new(-0.5 * s, -2 * s, 0), Color = green })
	local rightLeg = newPart(model, { Name = "RightLeg", Size = Vector3.new(1, 2, 1) * s, CFrame = torso.CFrame * CFrame.new(0.5 * s, -2 * s, 0), Color = green })

	-- Face (front = -Z, toward the camera).
	local eyes = {}
	for _, x in { -0.25, 0.25 } do
		local eye = newPart(model, {
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.18 * s,
			CFrame = head.CFrame * CFrame.new(x * s, 0.12 * s, -0.6 * s),
			Color = Color3.new(0, 0, 0),
			CanCollide = false,
		})
		weld(head, eye)
		table.insert(eyes, eye)
	end
	local mouth = newPart(model, {
		Name = "Mouth",
		Size = Vector3.new(0.45, 0.07, 0.05) * s,
		CFrame = head.CFrame * CFrame.new(0, -0.25 * s, -0.6 * s),
		Color = Color3.new(0, 0, 0),
		CanCollide = false,
	})
	weld(head, mouth)

	-- Ragdoll joints (inactive while anchored).
	socket(torso, head, Vector3.new(0, 1, 0) * s, Vector3.new(0, -0.6, 0) * s, 40)
	socket(torso, leftArm, Vector3.new(-1, 0.8, 0) * s, Vector3.new(0.5, 0.8, 0) * s, 90)
	socket(torso, rightArm, Vector3.new(1, 0.8, 0) * s, Vector3.new(-0.5, 0.8, 0) * s, 90)
	socket(torso, leftLeg, Vector3.new(-0.5, -1, 0) * s, Vector3.new(0, 1, 0) * s, 60)
	socket(torso, rightLeg, Vector3.new(0.5, -1, 0) * s, Vector3.new(0, 1, 0) * s, 60)

	local parts = { torso, head, leftArm, rightArm, leftLeg, rightLeg }
	local base = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			base[part] = part.CFrame
		end
	end
	return {
		model = model,
		parts = parts,
		torso = torso,
		head = head,
		eyes = eyes,
		mouth = mouth,
		baseCFrames = base,
	}
end

local function xEyes(host: Host)
	for _, eye in host.eyes do
		eye.Transparency = 1
		for _, angle in { math.rad(45), math.rad(-45) } do
			local bar = newPart(host.model, {
				Name = "XEye",
				Size = Vector3.new(0.34, 0.07, 0.05) * SCALE,
				CFrame = eye.CFrame * CFrame.Angles(0, 0, angle),
				Color = Color3.new(0, 0, 0),
				CanCollide = false,
				Massless = true,
			})
			weld(host.head, bar)
			-- Keep it attached during the remaining sway frames.
			host.baseCFrames[bar] = host.baseCFrames[host.head] * host.head.CFrame:ToObjectSpace(bar.CFrame)
		end
	end
	-- Mouth drops into a flat, open line.
	host.mouth.Size = Vector3.new(0.35, 0.16, 0.05) * SCALE
end

local function buildOverlay(): (ScreenGui, Frame, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = "Cinematic"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local fade = Instance.new("Frame")
	fade.Name = "Fade"
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.BackgroundTransparency = 1
	fade.ZIndex = 10
	fade.Parent = gui

	-- Letterbox bars.
	for _, y in { 0, 1 } do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, y)
		bar.Position = UDim2.fromScale(0, y)
		bar.Size = UDim2.new(1, 0, 0.11, 0)
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Parent = gui
	end

	local monitor = Instance.new("TextLabel")
	monitor.Name = "Vitals"
	monitor.AnchorPoint = Vector2.new(0, 1)
	monitor.Position = UDim2.new(0.04, 0, 0.86, 0)
	monitor.Size = UDim2.fromOffset(420, 40)
	monitor.BackgroundTransparency = 1
	monitor.Font = Enum.Font.Code
	monitor.TextSize = 26
	monitor.TextXAlignment = Enum.TextXAlignment.Left
	monitor.TextColor3 = Color3.fromRGB(90, 255, 120)
	monitor.TextStrokeTransparency = 0.5
	monitor.Text = ""
	monitor.Parent = gui
	return gui, fade, monitor
end

function CinematicController:IsPlaying(): boolean
	return playing
end

function CinematicController:PlayHostDefeat(): number
	if playing then
		return self.Duration
	end
	playing = true
	task.spawn(function()
		local cameraController = Loader.get("CameraController")
		local camera = workspace.CurrentCamera
		local gui, fade, monitor = buildOverlay()

		local scene = Instance.new("Folder")
		scene.Name = "CinematicScene"
		scene.Parent = workspace

		TweenService:Create(fade, TweenInfo.new(0.6), { BackgroundTransparency = 0 }):Play()
		task.wait(0.7)

		-- Stage: floor, backdrop, spotlight.
		cameraController:SetCinematic(true)
		local floor = newPart(scene, {
			Name = "Floor",
			Size = Vector3.new(200, 2, 200),
			CFrame = CFrame.new(SCENE_ORIGIN - Vector3.new(0, 1, 0)),
			Color = Color3.fromRGB(40, 40, 48),
		})
		newPart(scene, {
			Name = "Backdrop",
			Size = Vector3.new(200, 120, 2),
			CFrame = CFrame.new(SCENE_ORIGIN + Vector3.new(0, 60, 40)),
			Color = Color3.fromRGB(18, 18, 26),
		})
		local lamp = newPart(scene, {
			Name = "Spot",
			Size = Vector3.one,
			CFrame = CFrame.lookAt(SCENE_ORIGIN + Vector3.new(0, 40, -20), SCENE_ORIGIN),
			Transparency = 1,
			CanCollide = false,
		})
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Range = 70
		spot.Angle = 50
		spot.Brightness = 6
		spot.Color = Color3.fromRGB(255, 245, 230)
		spot.Parent = lamp
		local _ = floor

		local host = buildHost(scene, SCENE_ORIGIN)
		local tint = Instance.new("ColorCorrectionEffect")
		tint.Name = "CinematicTint"
		tint.Parent = Lighting

		local start = os.clock()
		local stage = "stand"
		local collapseAt = 5.2 - 0.7
		local xAt = 4.6 - 0.7
		local sickAt = 3.0 - 0.7
		local fadeOutAt = 8.2 - 0.7
		local didX, didCollapse, didFadeOut = false, false, false

		TweenService:Create(fade, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()

		local connection
		local flatlined = false
		local sounds = Loader.get("SoundController")
		connection = RunService.RenderStepped:Connect(function()
			local t = os.clock() - start

			-- Vitals readout.
			local bpm = if t < sickAt then 90 + t * 12 elseif t < xAt then 140 + (t - sickAt) * 40 else 0
			if t >= xAt then
				if not flatlined then
					flatlined = true
					sounds:Play("Flatline")
				end
				monitor.TextColor3 = Color3.fromRGB(255, 70, 70)
				monitor.Text = "♥ 0 BPM  ———— FLATLINE"
			else
				local beat = if math.sin(t * bpm / 60 * math.pi * 2) > 0.7 then "♥" else "♡"
				monitor.Text = `{beat} {math.floor(bpm)} BPM   HOST: {if t < sickAt then "INFECTED" else "CRITICAL"}`
			end

			-- Sick tint ramps in.
			local sick = math.clamp((t - sickAt) / 1.5, 0, 1)
			tint.Saturation = -0.4 * sick
			tint.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(200, 255, 190), sick)

			if stage == "stand" then
				-- Sway, plus coughing shakes once sick.
				local sway = math.sin(t * 1.6) * math.rad(3 + sick * 6)
				local shake = if sick > 0 then math.sin(t * 40) * math.rad(2) * sick else 0
				local pivot = CFrame.new(SCENE_ORIGIN) * CFrame.Angles(shake, 0, sway)
				for part, base in host.baseCFrames do
					if part.Anchored then
						part.CFrame = pivot * CFrame.new(SCENE_ORIGIN):ToObjectSpace(base)
					end
				end
			end

			if not didX and t >= xAt then
				didX = true
				xEyes(host)
			end

			if not didCollapse and t >= collapseAt then
				didCollapse = true
				stage = "ragdoll"
				for _, part in host.model:GetDescendants() do
					if part:IsA("BasePart") then
						part.Anchored = false
					end
				end
				-- Topple backward with a slight twist.
				host.torso:ApplyImpulse(Vector3.new(6, 0, 30) * host.torso.AssemblyMass)
				host.head:ApplyImpulse(Vector3.new(0, 0, 12) * host.head.AssemblyMass)
			end

			-- Camera: slow push-in on the face, then follow the fall.
			local focus = if stage == "stand"
				then host.head.Position - Vector3.new(0, 1.5, 0)
				else host.torso.Position + Vector3.new(0, 1, 0)
			local push = math.clamp(t / collapseAt, 0, 1)
			local distance = 34 - push * 14 + (if stage == "ragdoll" then 10 else 0)
			local eye = focus + Vector3.new(6, 4 + (if stage == "ragdoll" then 12 else 0), -distance)
			camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, focus), if t < 0.1 then 1 else 0.08)
			camera.FieldOfView = 50

			if not didFadeOut and t >= fadeOutAt then
				didFadeOut = true
				TweenService:Create(fade, TweenInfo.new(0.6), { BackgroundTransparency = 0 }):Play()
			end
		end)

		task.wait(self.Duration - 0.7)
		connection:Disconnect()
		scene:Destroy()
		tint:Destroy()
		cameraController:SetCinematic(false)
		TweenService:Create(fade, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		task.wait(0.6)
		gui:Destroy()
		playing = false
	end)
	return self.Duration
end

function CinematicController:Start()
	Remotes.event(Remotes.Names.Notify).OnClientEvent:Connect(function(kind: string, payload: any)
		if kind == "MatchEnd" and type(payload) == "table" and payload.Cinematic then
			self:PlayHostDefeat()
		end
	end)
end

return CinematicController
