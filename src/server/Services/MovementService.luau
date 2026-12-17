--!strict
--[[
	MovementService (ModuleScript, ServerScriptService.Server.Services.MovementService)

	Server side of the movement system. The client (MovementController) simulates
	movement for responsiveness; the server:
	- Validates stance requests (StanceChanged) and owns the replicated "Stance"
	  attribute, Humanoid.HipHeight, and the server-side pose, so hitboxes used by
	  combat match the stance (crouch/prone/slide are lower/smaller targets).
	- Receives lean and look pitch (unreliable, throttled) and replicates them as
	  character attributes ("Lean", "LookPitch") for other clients' third-person pose.
	- Runs a lightweight horizontal speed check and rubber-bands players that move
	  faster than any legitimate movement allows.

	API:
		MovementService:GetStance(player): string
		MovementService:MarkTeleport(player)          -- call after server teleports
		MovementService:Exempt(player, seconds)       -- e.g. after an explosion knockback
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local MovementConfig = require(Shared.Config.MovementConfig)
local CharacterPose = require(Shared.Movement.CharacterPose)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)

local MovementService = {
	Priority = 15,
}

local VALID_STANCES = { Stand = true, Crouch = true, Prone = true, Slide = true }
local CHECK_INTERVAL = 0.25
local STRIKES_TO_CORRECT = 3

type Track = {
	stanceTimes: { number },
	lastPosition: Vector3?,
	lastValid: CFrame?,
	strikes: number,
	exemptUntil: number,
	lastLookSend: number,
	lastPoseWrite: number,
	climbSeenAt: number,
}

local tracks: { [Player]: Track } = {}

local function getTrack(player: Player): Track
	local track = tracks[player]
	if not track then
		track = {
			stanceTimes = {},
			lastPosition = nil,
			lastValid = nil,
			strikes = 0,
			exemptUntil = 0,
			lastLookSend = 0,
			lastPoseWrite = 0,
			climbSeenAt = 0,
		}
		tracks[player] = track
	end
	return track
end

local function getAlive(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function refreshPose(character: Model)
	local motors, bases = CharacterPose.getMotors(character)
	if not motors or not bases then
		return
	end
	local stance = (character:GetAttribute("Stance") or "Stand") :: string
	local lean = (character:GetAttribute("Lean") or 0) :: number
	local pitch = (character:GetAttribute("LookPitch") or 0) :: number
	local holding = character:GetAttribute("EquippedWeapon") ~= nil and character:GetAttribute("EquippedWeapon") ~= ""
	local aiming = character:GetAttribute("Aiming") == true
	CharacterPose.write(motors, bases, CharacterPose.compute(stance, lean, pitch, holding, aiming, character:GetAttribute("Reloading") == true))
end

function MovementService:GetStance(player: Player): string
	local character = player.Character
	return (character and character:GetAttribute("Stance") or "Stand") :: string
end

function MovementService:MarkTeleport(player: Player)
	local track = getTrack(player)
	track.lastPosition = nil
	track.lastValid = nil
	track.strikes = 0
end

function MovementService:Exempt(player: Player, seconds: number)
	local track = getTrack(player)
	track.exemptUntil = math.max(track.exemptUntil, os.clock() + seconds)
	track.lastPosition = nil
end

local function onStanceRequest(player: Player, requested: any)
	local character, humanoid, root = getAlive(player)
	if not character or not humanoid or not root then
		return
	end
	if type(requested) ~= "string" or not VALID_STANCES[requested] then
		return
	end

	-- Rate limit: keep timestamps from the last second.
	local track = getTrack(player)
	local now = os.clock()
	local times = track.stanceTimes
	while times[1] and now - times[1] > 1 do
		table.remove(times, 1)
	end
	if #times >= MovementConfig.ServerStanceRateLimit then
		Remotes.event(Remotes.Names.StanceChanged):FireClient(player, character:GetAttribute("Stance"))
		return
	end
	table.insert(times, now)

	-- Slides need real speed (generous margin for latency).
	if requested == "Slide" then
		local velocity = root.AssemblyLinearVelocity
		local horizontal = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		if horizontal < MovementConfig.SlideMinEntrySpeed * 0.6 then
			requested = "Crouch"
			Remotes.event(Remotes.Names.StanceChanged):FireClient(player, requested)
		end
	end

	character:SetAttribute("Stance", requested)
	local baseHip = humanoid:GetAttribute("BaseHipHeight")
	if type(baseHip) == "number" then
		humanoid.HipHeight = baseHip + (MovementConfig.HipOffset :: any)[requested]
	end
	refreshPose(character)
end

local function onLookUpdate(player: Player, pitch: any, lean: any, climbing: any)
	local character = getAlive(player)
	if not character then
		return
	end
	if type(pitch) ~= "number" or type(lean) ~= "number" or pitch ~= pitch or lean ~= lean then
		return
	end
	local track = getTrack(player)
	local now = os.clock()
	if now - track.lastLookSend < 1 / (MovementConfig.LookSendRate * 2) then
		return
	end
	track.lastLookSend = now

	pitch = math.floor(math.clamp(pitch, -1.4, 1.4) * 50 + 0.5) / 50
	lean = math.floor(math.clamp(lean, -1, 1) * 20 + 0.5) / 20
	if character:GetAttribute("LookPitch") ~= pitch then
		character:SetAttribute("LookPitch", pitch)
	end
	if character:GetAttribute("Lean") ~= lean then
		character:SetAttribute("Lean", lean)
	end
	-- Cosmetic climb pose for other clients; cleared by speedCheck when updates stop.
	local isClimbing = climbing == true
	if isClimbing then
		track.climbSeenAt = now
	end
	if (character:GetAttribute("Climbing") == true) ~= isClimbing then
		character:SetAttribute("Climbing", isClimbing)
	end
	-- Server-side hitbox pose for look/lean: capped at 4 Hz (each write replicates 9 joints).
	-- Clients pose other players from the attributes anyway, so this only affects hit detection.
	if now - track.lastPoseWrite >= 0.25 then
		track.lastPoseWrite = now
		refreshPose(character)
	end
end

local accumulator = 0
local function speedCheck(dt: number)
	accumulator += dt
	if accumulator < CHECK_INTERVAL then
		return
	end
	local elapsed = accumulator
	accumulator = 0

	local limit = MovementConfig.MaxLegitSpeed * MovementConfig.ServerSpeedTolerance
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local _, humanoid, root = getAlive(player)
		local track = tracks[player]
		if humanoid and root and track then
			local character = player.Character
			if character and character:GetAttribute("Climbing") == true and now - track.climbSeenAt > 0.6 then
				character:SetAttribute("Climbing", false)
			end
			local position = root.Position
			if now < track.exemptUntil or humanoid.SeatPart then
				track.lastPosition = position
				track.lastValid = root.CFrame
				track.strikes = 0
			elseif track.lastPosition then
				local delta = position - track.lastPosition
				local speed = Vector3.new(delta.X, 0, delta.Z).Magnitude / elapsed
				if speed > limit then
					track.strikes += 1
					if track.strikes >= STRIKES_TO_CORRECT and track.lastValid then
						warn(`[MovementService] {player.Name} moving {math.floor(speed)} studs/s, correcting`)
						root.AssemblyLinearVelocity = Vector3.zero
						player.Character:PivotTo(track.lastValid)
						position = track.lastValid.Position
						track.strikes = 0
					end
				else
					track.strikes = 0
					track.lastValid = root.CFrame
				end
				track.lastPosition = position
			else
				track.lastPosition = position
				track.lastValid = root.CFrame
			end
		end
	end
end

function MovementService:Init()
	Remotes.event(Remotes.Names.StanceChanged).OnServerEvent:Connect(onStanceRequest)
	Remotes.unreliable(Remotes.Names.LookUpdate).OnServerEvent:Connect(onLookUpdate)
	Players.PlayerRemoving:Connect(function(player)
		tracks[player] = nil
	end)
end

function MovementService:Start()
	RunService.Heartbeat:Connect(speedCheck)

	-- Weapon hold/aim state changes the server-side arm pose (hitboxes).
	Loader.get("CharacterService").CharacterSpawned:Connect(function(_player: Player, character: Model)
		for _, name in { "Aiming", "EquippedWeapon", "Reloading" } do
			character:GetAttributeChangedSignal(name):Connect(function()
				refreshPose(character)
			end)
		end
	end)
end

return MovementService
