--!strict
--[[
	AnimationController (ModuleScript, StarterPlayerScripts.Client.Controllers.AnimationController)

	Layered animation blending for the LOCAL character (animations played by the
	owning client replicate to everyone through the Animator).
	- Locomotion layer: picks one clip from the movement state (stance, speed,
	  sprint, airborne) and cross-fades to it; playback speed scales with
	  movement speed so feet don't slide.
	- Action layer: one-shots (mantle, vault, hard landing) over locomotion.

	Slots come from Shared/Config/AnimationConfig and are all empty until real
	animations exist. The stock Animate script is always removed from the local
	character (default Roblox walk must never show). While locomotion slots are
	incomplete, CharacterPoseController's procedural gait layer is the
	locomotion and this controller only plays filled action slots.

	API:
		AnimationController:PlayAction(slotName, speed?)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared.Config.AnimationConfig)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local AnimationController = {
	Priority = 40,
}

local tracks: { [string]: AnimationTrack } = {}
local currentLocomotion: string? = nil
local ownsLocomotion = false
local lastActionState = ""

local function loadTracks(character: Model)
	table.clear(tracks)
	currentLocomotion = nil
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid

	for slot, id in AnimationConfig.Slots do
		if id ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			local ok, track = pcall(function()
				return (animator :: Animator):LoadAnimation(animation)
			end)
			if ok and track then
				local isAction = slot == "Mantle" or slot == "Vault" or slot == "LandHard"
				track.Priority = if isAction then Enum.AnimationPriority.Action else Enum.AnimationPriority.Core
				track.Looped = not isAction
				tracks[slot] = track
			else
				warn(`[AnimationController] failed to load slot {slot} ({id})`)
			end
		end
	end

	ownsLocomotion = AnimationConfig.hasFullLocomotion()
	-- The stock Animate script never runs: either our clips own locomotion, or
	-- the procedural gait layer (CharacterPoseController) does.
	local animate = character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = false
		animate:Destroy()
	end
	local ours: { [AnimationTrack]: boolean } = {}
	for _, track in tracks do
		ours[track] = true
	end
	local function suppress(playing: AnimationTrack)
		-- Stock locomotion plays at Core/Idle/Movement priority; leave Action+ tracks alone.
		if not ours[playing] and playing.Priority.Value < Enum.AnimationPriority.Action.Value then
			playing:Stop(0)
		end
	end
	for _, playing in (animator :: Animator):GetPlayingAnimationTracks() do
		suppress(playing)
	end
	local connection = (animator :: Animator).AnimationPlayed:Connect(suppress)
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			connection:Disconnect()
		end
	end)
end

function AnimationController:PlayAction(slot: string, speed: number?)
	local track = tracks[slot]
	if track then
		track:Play(AnimationConfig.FadeTime * 0.5, 1, speed or 1)
	end
end

local function chooseLocomotion(state: any): (string, number)
	local speed = state.Speed
	if state.IsAirborne then
		return "Fall", 1
	end
	if state.Stance == "Slide" then
		return "Slide", 1
	end
	if state.Stance == "Prone" then
		return if speed > 0.5 then "ProneCrawl" else "ProneIdle", speed
	end
	if state.Stance == "Crouch" then
		return if speed > 0.5 then "CrouchWalk" else "CrouchIdle", speed
	end
	if speed < 0.5 then
		return "Idle", 0
	end
	return if state.IsSprinting then "Sprint" else "Walk", speed
end

local function step()
	local movement = Loader.get("MovementController")
	local state = movement:GetState()

	-- Action one-shots on state edges.
	local actionKey = if state.IsMantling then "Mantle" else ""
	if actionKey ~= lastActionState and actionKey ~= "" then
		AnimationController:PlayAction(actionKey)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			Loader.get("SoundController"):Play(actionKey, root)
		end
	end
	lastActionState = actionKey

	if not ownsLocomotion then
		return
	end
	local slot, speed = chooseLocomotion(state)
	local track = tracks[slot]
	if not track then
		return
	end
	if currentLocomotion ~= slot then
		local previous = currentLocomotion and tracks[currentLocomotion]
		if previous then
			previous:Stop(AnimationConfig.FadeTime)
		end
		track:Play(AnimationConfig.FadeTime)
		currentLocomotion = slot
	end
	local reference = AnimationConfig.ReferenceSpeed[slot]
	if reference then
		track:AdjustSpeed(math.clamp(speed / reference, 0.4, 1.6))
	end
end

function AnimationController:Start()
	if player.Character then
		task.spawn(loadTracks, player.Character)
	end
	player.CharacterAdded:Connect(loadTracks)
	RunService.Heartbeat:Connect(step)
end

return AnimationController
