--!strict
--[[
	CharacterPoseController (ModuleScript, StarterPlayerScripts.Client.Controllers.CharacterPoseController)

	Smoothly poses every player's R15 character on this client using
	Shared/Movement/CharacterPose (stance lowering, lean tilt, look pitch on the
	waist/neck). This is what makes third-person bodies of other players crouch,
	slide, go prone, lean and aim up/down.

	- Other players: driven by replicated character attributes Stance/Lean/LookPitch.
	- Local player: driven directly by MovementController/CameraController (no
	  network delay), visible in the debug third-person view and in shadows.

	The server snaps the same pose for hit detection (MovementService); this
	controller only adds smoothing, writing Motor6D.C0 every frame.
	Characters farther than FAR_DISTANCE update at a reduced rate.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterPose = require(Shared.Movement.CharacterPose)
local MovementConfig = require(Shared.Config.MovementConfig)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local CharacterPoseController = {
	Priority = 30,
}

local FAR_DISTANCE = 220
local FAR_INTERVAL = 0.15

type Entry = {
	motors: CharacterPose.Motors?,
	bases: { [string]: CFrame }?,
	current: CharacterPose.Offsets,
	lastUpdate: number,
}

local entries: { [Model]: Entry } = {}

local function getEntry(character: Model): Entry?
	local entry = entries[character]
	if not entry then
		entry = { motors = nil, bases = nil, current = {}, lastUpdate = 0 }
		entries[character] = entry
		character.Destroying:Connect(function()
			entries[character] = nil
		end)
		character.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				entries[character] = nil
			end
		end)
	end
	assert(entry)
	if not entry.motors then
		local motors, bases = CharacterPose.getMotors(character)
		if not motors then
			return nil
		end
		entry.motors = motors
		entry.bases = bases
	end
	return entry
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local cameraPosition = camera.CFrame.Position
	local t = os.clock()
	local alphaBase = 1 - math.exp(-MovementConfig.StanceBlendSpeed * dt)

	local movement = Loader.get("MovementController")
	local cameraController = Loader.get("CameraController")

	for _, other in Players:GetPlayers() do
		local character = other.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if character and humanoid and root and humanoid.Health > 0 then
			local entry = getEntry(character)
			if entry and entry.motors and entry.bases then
				local far = (root.Position - cameraPosition).Magnitude > FAR_DISTANCE
				if not far or t - entry.lastUpdate >= FAR_INTERVAL then
					local elapsed = if entry.lastUpdate > 0 then math.min(t - entry.lastUpdate, 0.25) else dt
					entry.lastUpdate = t

					local stance: string, lean: number, pitch: number
					if other == player then
						local state = movement:GetState()
						local _, lookPitch = cameraController:GetLook()
						stance, lean, pitch = state.Stance, state.Lean, lookPitch
					else
						stance = (character:GetAttribute("Stance") or "Stand") :: string
						lean = (character:GetAttribute("Lean") or 0) :: number
						pitch = (character:GetAttribute("LookPitch") or 0) :: number
					end

					local equipped = character:GetAttribute("EquippedWeapon")
					local holding = equipped ~= nil and equipped ~= ""
					local aiming = character:GetAttribute("Aiming") == true
					local target = CharacterPose.compute(stance, lean, pitch, holding, aiming, character:GetAttribute("Reloading") == true)
					local alpha = if far then 1 else 1 - math.exp(-MovementConfig.StanceBlendSpeed * elapsed)
					if not far and elapsed == dt then
						alpha = alphaBase
					end
					CharacterPose.blend(entry.current, target, alpha)
					CharacterPose.write(entry.motors, entry.bases, entry.current)
				end
			end
		end
	end
end

function CharacterPoseController:Start()
	-- After the Animator has evaluated (Stepped happens before physics, after animation).
	RunService.PreSimulation:Connect(step)
end

return CharacterPoseController
