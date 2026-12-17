--!strict
--[[
	DeathCamController (ModuleScript, StarterPlayerScripts.Client.Weapons.DeathCamController)
	Auto-loaded. Spectate-the-killer death cam. On the server's "death" feedback (which
	carries killerModel), waits a beat on your own body (the camera controller's death
	orbit), then follows the killer from over their shoulder until you respawn, the
	killer dies or leaves, or the match leaves the Stage phase.

	It writes Camera.CFrame in a render step bound after the main camera, so it never
	toggles CameraController state and cannot fight cutscenes (it stops outside "Stage").
	Tunables: CombatConfig.Feedback.DeathCam.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Net.Remotes)
local CombatConfig = require(Shared.Weapons.CombatConfig)

local localPlayer = Players.LocalPlayer

local DeathCamController = { Priority = 90 }

local BIND = "CW_DeathCam"
local active = false
local token = 0
local camCf: CFrame? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function stop()
	token += 1
	if active then
		active = false
		camCf = nil
		RunService:UnbindFromRenderStep(BIND)
	end
end

local function alive(model: Model?): boolean
	if not model or not model.Parent then
		return false
	end
	local h = model:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0
end

local function inStage(): boolean
	local match = ReplicatedStorage:FindFirstChild("Match")
	return match == nil or match:GetAttribute("Phase") == "Stage"
end

local function start(killer: Model)
	local cfg = CombatConfig.Feedback.DeathCam
	token += 1
	local my = token
	task.delay(cfg.Delay, function()
		if my ~= token or not alive(killer) or not inStage() then
			return
		end
		local mine = localPlayer.Character
		if mine and alive(mine) then
			return -- already respawned
		end
		active = true
		local exclude: { Instance } = { killer }
		if mine then
			table.insert(exclude, mine)
		end
		for _, name in { "ClientFx", "CombatFx" } do
			local f = Workspace:FindFirstChild(name)
			if f then
				table.insert(exclude, f)
			end
		end
		params.FilterDescendantsInstances = exclude
		RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 10, function(dt)
			local root = killer:FindFirstChild("HumanoidRootPart") :: BasePart?
			if my ~= token or not root or not alive(killer) or not inStage() then
				stop()
				return
			end
			local head = killer:FindFirstChild("Head") :: BasePart?
			local focus = (if head then head.Position else root.Position + Vector3.new(0, 1.5, 0))
			local look = root.CFrame.LookVector
			local desired = focus
				- look * cfg.Distance
				+ root.CFrame.RightVector * cfg.Shoulder
				+ Vector3.new(0, cfg.Height, 0)
			local hit = Workspace:Raycast(focus, desired - focus, params)
			if hit then
				desired = hit.Position + (focus - desired).Unit * 0.5
			end
			local target = CFrame.lookAt(desired, focus + look * 25)
			camCf = if camCf then camCf:Lerp(target, 1 - math.exp(-8 * dt)) else target
			Workspace.CurrentCamera.CFrame = camCf :: CFrame
		end)
	end)
end

function DeathCamController:Start()
	Remotes.event(Remotes.Names.CombatFeedback).OnClientEvent:Connect(function(kind: string, data: any)
		if kind == "death" and type(data) == "table" and CombatConfig.Feedback.DeathCam.Enabled then
			local killer = data.killerModel
			if typeof(killer) == "Instance" and killer:IsA("Model") then
				start(killer)
			end
		end
	end)
	localPlayer.CharacterAdded:Connect(stop)
end

return DeathCamController
