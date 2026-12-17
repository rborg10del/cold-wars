--!strict
--[[
	CharacterPoseController (ModuleScript, StarterPlayerScripts.Client.Controllers.CharacterPoseController)

	Code-driven animation for every R15 body this client sees: players, combat
	bots and decoys (workspace.CombatNPCs models with IsBot / IsDecoy).

	Two layers, written every frame (PreSimulation) into Motor6D.C0, or into
	AnimationConstraint.Transform on Avatar Joint Upgrade rigs (see CharacterPose):
	1. Stance layer (Shared/Movement/CharacterPose.compute): crouch/slide/prone
	   lowering, lean, look pitch, weapon hold/aim/reload arms. Smoothly blended.
	2. Gait layer (CharacterPose.gait): walk/run/sprint stride, crouch-walk, prone
	   crawl, airborne tuck, landing squat, idle breathing. Driven by the body's
	   actual velocity so feet roughly match ground speed.

	The gait layer is directional (strafe steps, backpedal, lower body turned toward the
	travel direction with the torso countering), momentum-driven (lean into acceleration,
	bank into turns) and turns off PER STATE for players once AnimationConfig has clips for
	that state (AnimationConfig.covers); bots/decoys have no clips and always use it.
	AnimationController removes the stock Animate script so the default walk never shows.

	- Other players: stance from replicated attributes Stance/Lean/LookPitch.
	- Local player: straight from MovementController/CameraController.
	The server snaps the stance layer only, for hitboxes (MovementService).
	Far characters update at a reduced rate and skip the gait layer.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared.Config.AnimationConfig)
local CharacterPose = require(Shared.Movement.CharacterPose)
local MovementConfig = require(Shared.Config.MovementConfig)
local SoundConfig = require(Shared.Config.SoundConfig)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer
local P = AnimationConfig.Procedural

local CharacterPoseController = {
	Priority = 30,
}

type Entry = {
	motors: CharacterPose.Motors?,
	bases: { [string]: CFrame }?,
	current: CharacterPose.Offsets,
	lastUpdate: number,
	phase: number,
	airborne: boolean,
	lowestVy: number,
	land: number,
	sprint: number,
	groundedAt: number, -- last remote ground probe time
	grounded: boolean,
	floor: BasePart?, -- last probed floor part (footstep surface)
	slideSound: Sound?,
	localVelocity: Vector3, -- last horizontal velocity in the body's frame
	accel: Vector3, -- smoothed acceleration in the body's frame
	yaw: number, -- last root yaw
	turn: number, -- smoothed yaw rate (rad/s, + = right)
	lastPosition: Vector3?,
	velocity: Vector3, -- smoothed world velocity from position deltas
}

local entries: { [Model]: Entry } = {}
-- The local body's gait state, for the camera (head motion follows the body).
local localGait = { phase = 0, accel = Vector3.zero, turn = 0, sprint = 0, grounded = true }
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local EMPTY: CharacterPose.Offsets = {}

local function getEntry(character: Model, untagged: boolean): Entry?
	local entry = entries[character]
	if not entry then
		local fresh: Entry = {
			motors = nil,
			bases = nil,
			current = {},
			lastUpdate = 0,
			phase = 0,
			airborne = false,
			lowestVy = 0,
			land = 0,
			sprint = 0,
			groundedAt = 0,
			grounded = true,
			floor = nil,
			slideSound = nil,
			localVelocity = Vector3.zero,
			accel = Vector3.zero,
			yaw = 0,
			turn = 0,
			lastPosition = nil,
			velocity = Vector3.zero,
		}
		entry = fresh
		entries[character] = fresh
		character.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				entries[character] = nil
			end
		end)
	end
	assert(entry)
	if not entry.motors then
		local motors, bases
		if untagged then
			motors, bases = CharacterPose.getMotorsUntagged(character)
		else
			motors, bases = CharacterPose.getMotors(character)
		end
		if not motors then
			return nil
		end
		entry.motors = motors
		entry.bases = bases
	end
	return entry
end

-- Returns the floor part under the body, or nil when airborne.
local function probeFloor(character: Model, root: BasePart, humanoid: Humanoid): BasePart?
	rayParams.FilterDescendantsInstances = { character }
	local length = humanoid.HipHeight + root.Size.Y * 0.5 + P.GroundProbe
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -length, 0), rayParams)
	return if hit and hit.Instance:IsA("BasePart") then hit.Instance else nil
end

local function poseOne(
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	isLocal: boolean,
	untagged: boolean,
	cameraPosition: Vector3,
	t: number,
	dt: number
)
	local entry = getEntry(character, untagged)
	if not entry or not entry.motors or not entry.bases then
		return
	end
	local distance = (root.Position - cameraPosition).Magnitude
	local far = distance > P.MaxPoseDistance
	if far and t - entry.lastUpdate < P.FarPoseInterval then
		return
	end
	local elapsed = if entry.lastUpdate > 0 then math.min(t - entry.lastUpdate, 0.25) else dt
	entry.lastUpdate = t

	-- Stance layer inputs.
	local stance: string, lean: number, pitch: number
	local airborne: boolean
	local sprinting = false
	local climbing = false
	if isLocal then
		local state = Loader.get("MovementController"):GetState()
		local _, lookPitch = Loader.get("CameraController"):GetLook()
		stance, lean, pitch = state.Stance, state.Lean, lookPitch
		airborne = state.IsAirborne
		sprinting = state.IsSprinting
		climbing = state.IsClimbing
	else
		stance = (character:GetAttribute("Stance") or "Stand") :: string
		lean = (character:GetAttribute("Lean") or 0) :: number
		pitch = (character:GetAttribute("LookPitch") or 0) :: number
		climbing = character:GetAttribute("Climbing") == true
		if far then
			airborne = false
		else
			-- Ground probe at most every GroundProbeInterval per body.
			if t - entry.groundedAt >= P.GroundProbeInterval then
				entry.groundedAt = t
				entry.floor = probeFloor(character, root, humanoid)
				entry.grounded = entry.floor ~= nil
			end
			airborne = not entry.grounded
		end
	end

	local equipped = character:GetAttribute("EquippedWeapon")
	local holding = equipped ~= nil and equipped ~= ""
	local aiming = character:GetAttribute("Aiming") == true
	local target =
		CharacterPose.compute(stance, lean, pitch, holding, aiming, character:GetAttribute("Reloading") == true)
	local alpha = if far then 1 else 1 - math.exp(-MovementConfig.StanceBlendSpeed * elapsed)
	CharacterPose.blend(entry.current, target, alpha)

	-- Players whose current movement state has clips (AnimationConfig.covers) skip the gait;
	-- bots and decoys never have clips.
	-- Velocity from the root's position delta (smoothed): works the same for the local
	-- body, replicated bodies and climbers moved by CFrame; teleports are ignored.
	local position = root.CFrame.Position
	if entry.lastPosition and elapsed > 0 then
		local raw = (position - entry.lastPosition) / elapsed
		if raw.Magnitude < P.MaxPoseVelocity then
			entry.velocity += (raw - entry.velocity) * (1 - math.exp(-P.VelocitySmoothing * elapsed))
		end
	end
	entry.lastPosition = position
	local velocity = entry.velocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	if not isLocal then
		sprinting = stance == "Stand" and speed > (MovementConfig.WalkSpeed + MovementConfig.SprintSpeed) * 0.5
	end
	local clipState = AnimationConfig.stateOf(stance, speed, sprinting, airborne, climbing)
	local clipped = not untagged and AnimationConfig.covers(clipState)

	if clipped or far or distance > P.GaitDistance then
		if entry.slideSound then
			(entry.slideSound :: Sound):Destroy()
			entry.slideSound = nil
		end
		CharacterPose.write(entry.motors, entry.bases, entry.current, clipped)
		return
	end

	-- Gait layer: body-relative velocity, smoothed acceleration and turn rate (momentum).
	local rootCFrame = root.CFrame
	local localVelocity = rootCFrame:VectorToObjectSpace(Vector3.new(velocity.X, 0, velocity.Z))
	local momentumAlpha = 1 - math.exp(-P.MomentumSmoothing * elapsed)
	if elapsed > 0 then
		local rawAccel = (localVelocity - entry.localVelocity) / elapsed
		entry.accel += (rawAccel - entry.accel) * momentumAlpha
		local look = rootCFrame.LookVector
		local yaw = math.atan2(-look.X, -look.Z)
		local dYaw = (yaw - entry.yaw + math.pi) % (2 * math.pi) - math.pi
		entry.turn += (-dYaw / elapsed - entry.turn) * momentumAlpha
		entry.yaw = yaw
	end
	entry.localVelocity = localVelocity
	if isLocal then
		localGait.accel = entry.accel
		localGait.turn = entry.turn
		localGait.sprint = entry.sprint
		localGait.grounded = not airborne
	end
	entry.sprint += ((if sprinting then 1 else 0) - entry.sprint) * (1 - math.exp(-8 * elapsed))

	local sounds = Loader.get("SoundController")
	local audible = distance <= SoundConfig.FootstepRange
	if airborne then
		entry.lowestVy = math.min(entry.lowestVy, velocity.Y)
	elseif entry.airborne then
		local impact = -entry.lowestVy
		if impact > P.LandMinSpeed then
			entry.land = math.max(entry.land, math.clamp(impact / P.LandFullSpeed, 0.25, 1))
			if audible then
				sounds:Play("Land", root, math.clamp(impact / P.LandFullSpeed, 0.4, 1))
			end
		end
		entry.lowestVy = 0
	end

	-- Slide loop (3D) while sliding on the ground.
	local sliding = stance == "Slide" and not airborne and audible
	if sliding and not entry.slideSound then
		entry.slideSound = sounds:Loop("SlideLoop", root)
	elseif not sliding and entry.slideSound then
		(entry.slideSound :: Sound):Destroy()
		entry.slideSound = nil
	end
	entry.airborne = airborne
	entry.land = math.max(0, entry.land - P.LandRecover * elapsed * math.max(entry.land, 0.3))

	local previousPhase = entry.phase
	entry.phase = CharacterPose.advancePhase(entry.phase, speed, elapsed, P, entry.turn)
	if isLocal then
		localGait.phase = entry.phase
	end
	-- A foot lands each time the stride crosses 0 or pi.
	if
		audible
		and not airborne
		and speed >= SoundConfig.FootstepMinSpeed
		and math.floor(previousPhase / math.pi) ~= math.floor(entry.phase / math.pi)
	then
		local floor = entry.floor
		if isLocal then
			floor = probeFloor(character, root, humanoid)
		end
		sounds:Footstep(root, floor, stance, math.clamp(speed / MovementConfig.WalkSpeed, 0.6, 1.3))
	end
	if speed < 0.5 and math.abs(entry.turn) < P.TurnStepMin then
		-- Settle feet back together when stopping.
		local settle = math.sin(entry.phase)
		if math.abs(settle) > 0.05 then
			entry.phase = (entry.phase + (if settle > 0 then -1 else 1) * elapsed * 4) % (2 * math.pi)
		end
	end

	if climbing then
		-- Climbers move by CFrame (no velocity): drive the cycle by time instead.
		airborne = false
		entry.phase = (entry.phase + elapsed * P.ClimbCycleRate * 2 * math.pi) % (2 * math.pi)
	end

	local gait = if humanoid.Sit
		then EMPTY
		else CharacterPose.gait({
			stance = stance,
			speed = speed,
			moveX = localVelocity.X,
			moveZ = -localVelocity.Z,
			accelX = entry.accel.X,
			accelZ = -entry.accel.Z,
			turn = entry.turn,
			aiming = aiming,
			phase = entry.phase,
			airborne = airborne,
			verticalVelocity = velocity.Y,
			land = entry.land,
			sprint = entry.sprint,
			holding = holding,
			time = t,
			climbing = climbing,
		}, P)
	CharacterPose.writeLayered(entry.motors, entry.bases, entry.current, gait)
end

local function step(dt: number)
	local cameraPosition = workspace.CurrentCamera.CFrame.Position
	local t = os.clock()

	for _, other in Players:GetPlayers() do
		local character = other.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if character and humanoid and root and humanoid.Health > 0 then
			poseOne(character, humanoid, root, other == player, false, cameraPosition, t, dt)
		end
	end

	local npcs = workspace:FindFirstChild("CombatNPCs")
	if npcs then
		for _, model in npcs:GetChildren() do
			if model:IsA("Model") and (model:GetAttribute("IsBot") or model:GetAttribute("IsDecoy")) then
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
				if humanoid and root and humanoid.Health > 0 then
					poseOne(model, humanoid, root, false, true, cameraPosition, t, dt)
				end
			end
		end
	end
end

-- Gait phase (radians; a foot lands at 0 and pi), smoothed body-space acceleration,
-- turn rate and sprint blend of the local character. Read by CameraController.
function CharacterPoseController:GetLocalGait()
	return localGait
end

function CharacterPoseController:Start()
	RunService.PreSimulation:Connect(step)
end

return CharacterPoseController
