--!strict
--[[
	HitReactionController (ModuleScript, StarterPlayerScripts.Client.Weapons.HitReactionController)
	Auto-loaded. Plays hit reactions on any R15 body (players, bots, decoys) from the
	server's HitReaction broadcast (DamageService, CombatConfig.HitReactions):
	  * flinch: the torso bends away from the shot and the head snaps on headshots,
	    written into Waist/Neck Motor6D.Transform (the foundation pose layer writes C0,
	    so the two stack), decaying over FlinchTime;
	  * stagger (big single hit): larger bend plus a camera jolt for the local victim.
	The local victim's regular aim punch stays in WeaponController ("damaged" feedback).
	Purely cosmetic; the slow from a stagger is the server's Staggered status.
	If real animation clips later drive Waist/Neck, the Animator overwrites Transform
	and the flinch simply stops showing; move it into the pose layer then.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.Weapons.CombatConfig)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local HitReactionController = { Priority = 125 }

local cfg = CombatConfig.HitReactions
local localPlayer = Players.LocalPlayer

type Reaction = {
	waist: Motor6D?,
	neck: Motor6D?,
	axis: Vector3, -- bend axis in the torso's local space
	strength: number,
	head: number,
	started: number,
	duration: number,
}

local active: { [Model]: Reaction } = {}

local function motor(model: Model, partName: string, motorName: string): Motor6D?
	local part = model:FindFirstChild(partName)
	local m = if part then part:FindFirstChild(motorName) else nil
	return if m and m:IsA("Motor6D") then m else nil
end

local function clear(model: Model, r: Reaction)
	if r.waist then
		r.waist.Transform = CFrame.identity
	end
	if r.neck then
		r.neck.Transform = CFrame.identity
	end
	active[model] = nil
end

local function onReaction(victim: any, strength: any, direction: any, zone: any, staggered: any)
	if typeof(victim) ~= "Instance" or not victim:IsA("Model") or not victim.Parent then
		return
	end
	if type(strength) ~= "number" or typeof(direction) ~= "Vector3" then
		return
	end
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = Workspace.CurrentCamera
	if not root or not camera then
		return
	end
	if (root.Position - camera.CFrame.Position).Magnitude > cfg.FlinchDistance then
		return
	end
	local isStagger = staggered == true
	if victim == localPlayer.Character and isStagger then
		local okCam, cam = pcall(Loader.get, "CameraController")
		if okCam and cam and cam.Kick then
			local right = root.CFrame.RightVector:Dot(direction)
			cam:Kick(3.5, right * -2, right * 6)
		end
	end

	-- Bend away from the shot: rotate about the horizontal axis perpendicular to it,
	-- expressed in the root's local space (pitch back for frontal hits, roll for side hits).
	local localDir = root.CFrame:VectorToObjectSpace(direction)
	local axis = Vector3.new(localDir.Z, 0, -localDir.X)
	axis = if axis.Magnitude > 1e-3 then axis.Unit else Vector3.xAxis

	local prev = active[victim]
	local carried = 0
	if prev then
		local t = (os.clock() - prev.started) / prev.duration
		carried = prev.strength * math.max(0, 1 - t)
	end
	local s = math.min(cfg.MaxStrength, strength + carried * 0.5)
	if isStagger then
		s = math.max(s, 1.2)
	end
	active[victim] = {
		waist = motor(victim, "UpperTorso", "Waist"),
		neck = motor(victim, "Head", "Neck"),
		axis = axis,
		strength = s,
		head = if zone == "Head" then 1 else 0.3,
		started = os.clock(),
		duration = cfg.FlinchTime * (if isStagger then 1.8 else 1),
	}
end

local function step()
	local now = os.clock()
	for model, r in active do
		local t = (now - r.started) / r.duration
		if t >= 1 or not model.Parent then
			clear(model, r)
			continue
		end
		-- fast attack (first 20%), eased settle
		local envelope = if t < 0.2 then t / 0.2 else (1 - (t - 0.2) / 0.8) ^ 2
		local angle = math.rad(cfg.FlinchAngle) * r.strength * envelope
		if r.waist then
			r.waist.Transform = CFrame.fromAxisAngle(r.axis, angle)
		end
		if r.neck then
			r.neck.Transform = CFrame.fromAxisAngle(r.axis, math.rad(cfg.HeadAngle) * r.head * r.strength * envelope)
		end
	end
end

function HitReactionController:Start()
	Remotes.unreliable(Remotes.Names.HitReaction).OnClientEvent:Connect(onReaction)
	RunService.PreRender:Connect(step)
end

return HitReactionController
