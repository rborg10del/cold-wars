--!strict
--[[
	AnimationController (ModuleScript, StarterPlayerScripts.Client.Controllers.AnimationController)

	Locomotion blend tree for the LOCAL character (overhaul D23). Clips played by the owning
	client on its Animator replicate to every other client, so this only runs for the local
	player; bots/decoys and all procedural layers are animated by CharacterPoseController.

	Each frame:
	1. Pick the movement state (AnimationConfig.stateOf: Idle, Move, Sprint, Crouch*, Prone*,
	   Slide, Air, Climb).
	2. If AnimationConfig.covers(state) (its clips exist), compute a target weight for every
	   clip: speed blends Walk ↔ Run, the body-relative direction blends F/B/L/R (cosine
	   weights, so diagonals mix two clips). A missing direction falls back to the forward clip
	   (played in reverse for backward). Otherwise all locomotion clips fade out and the
	   procedural gait (CharacterPoseController) carries that state.
	3. Weights move toward their targets at the transition's fade rate
	   (AnimationConfig.fade(from, to)); playback speed follows ground speed (no foot sliding).
	One-shots on movement edges: Jump, Mantle, Vault, Dive, LandHard (Action priority).

	The stock Animate script is always removed (the default Roblox walk must never show).

	API:
		AnimationController:PlayAction(slotName, speed?)
		AnimationController:GetState(): string   -- current locomotion state name
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared.Config.AnimationConfig)
local MovementConfig = require(Shared.Config.MovementConfig)
local Loader = require(Shared.Util.Loader)

local player = Players.LocalPlayer

local AnimationController = {
	Priority = 40,
}

local tracks: { [string]: AnimationTrack } = {}
local weights: { [string]: number } = {} -- current blended weight per locomotion slot
local currentState = "Idle"
local fadeRate = 1 / AnimationConfig.FadeTime
local rootPart: BasePart? = nil
local edges = { airborne = false, mantle = false, dive = false, lowestVy = 0, lastY = 0 }

local function loadTracks(character: Model)
	table.clear(tracks)
	table.clear(weights)
	rootPart = nil
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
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
				local oneShot = AnimationConfig.OneShots[slot] == true
				track.Priority = if oneShot then Enum.AnimationPriority.Action else Enum.AnimationPriority.Core
				track.Looped = not oneShot
				tracks[slot] = track
			else
				warn(`[AnimationController] failed to load slot {slot} ({id})`)
			end
		end
	end

	-- The stock Animate script never runs: our clips or the procedural gait own locomotion.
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
		track:Play(0.08, 1, speed or 1)
	end
end

function AnimationController:GetState(): string
	return currentState
end

-- Adds cosine direction weights for a F/B/L/R clip set into `out`, scaled by `amount`.
-- Missing directions fall back to the forward clip (reversed for B). Returns nothing;
-- `speeds` receives the playback sign per slot.
local function addDirectional(
	out: { [string]: number },
	signs: { [string]: number },
	prefix: string,
	fwd: number,
	side: number,
	amount: number
)
	local forwardSlot = prefix .. "F"
	local function put(dir: string, w: number, reverse: boolean)
		if w <= 0 then
			return
		end
		local slot = prefix .. dir
		local sign = 1
		if not tracks[slot] then
			slot = forwardSlot
			sign = if reverse then -1 else 1
		end
		if tracks[slot] then
			out[slot] = (out[slot] or 0) + w * amount
			signs[slot] = sign
		end
	end
	local f, b, r, l = math.max(0, fwd), math.max(0, -fwd), math.max(0, side), math.max(0, -side)
	local sum = f + b + r + l
	if sum <= 0 then
		put("F", 1, false)
		return
	end
	put("F", f / sum, false)
	put("B", b / sum, true)
	put("R", r / sum, false)
	put("L", l / sum, false)
end

local function targetsFor(
	state: string,
	speed: number,
	fwd: number,
	side: number
): ({ [string]: number }, { [string]: number }, number)
	local out: { [string]: number } = {}
	local signs: { [string]: number } = {}
	local reference = 1
	if state == "Move" then
		local runBlend = math.clamp(
			(speed - AnimationConfig.ReferenceSpeed.Walk)
				/ (AnimationConfig.ReferenceSpeed.Run - AnimationConfig.ReferenceSpeed.Walk),
			0,
			1
		)
		if not tracks.RunF then
			runBlend = 0
		end
		addDirectional(out, signs, "Walk", fwd, side, 1 - runBlend)
		if runBlend > 0 then
			addDirectional(out, signs, "Run", fwd, side, runBlend)
		end
		reference = if runBlend > 0.5 then AnimationConfig.ReferenceSpeed.Run else AnimationConfig.ReferenceSpeed.Walk
	elseif state == "CrouchMove" then
		addDirectional(out, signs, "Crouch", fwd, side, 1)
		reference = AnimationConfig.ReferenceSpeed.Crouch
	elseif state == "Sprint" then
		out.Sprint = 1
		reference = AnimationConfig.ReferenceSpeed.Sprint
	elseif state == "ProneMove" then
		out.ProneCrawl = 1
		reference = AnimationConfig.ReferenceSpeed.ProneCrawl
	elseif state == "Climb" then
		out.Climb = 1
		reference = 0 -- climbing plays at 1x (no ground speed)
	else
		local slot = AnimationConfig.States[state]
		if slot then
			out[slot] = 1
		end
		reference = 0
	end
	return out, signs, reference
end

local function step(dt: number)
	local movement = Loader.get("MovementController")
	local state = movement:GetState()
	local root = rootPart

	-- One-shots on movement edges (also played procedurally by the pose layer).
	local sounds = Loader.get("SoundController")
	if state.IsMantling and not edges.mantle then
		local slot = if state.IsVaulting and tracks.Vault then "Vault" else "Mantle"
		AnimationController:PlayAction(slot)
		if root then
			sounds:Play("Mantle", root)
		end
	end
	edges.mantle = state.IsMantling
	if state.IsDiving and not edges.dive then
		AnimationController:PlayAction("Dive")
	end
	edges.dive = state.IsDiving
	-- Vertical speed from the root's height change (cheap, and the same on every rig).
	local y = if root then root.CFrame.Position.Y else edges.lastY
	local vy = if dt > 0 then (y - edges.lastY) / dt else 0
	edges.lastY = y
	if state.IsAirborne then
		if not edges.airborne and vy > 5 then
			AnimationController:PlayAction("Jump")
		end
		edges.lowestVy = math.min(edges.lowestVy, vy)
	elseif edges.airborne then
		if -edges.lowestVy > MovementConfig.LandingHardFall then
			AnimationController:PlayAction("LandHard")
		end
		edges.lowestVy = 0
	end
	edges.airborne = state.IsAirborne

	-- Locomotion state and transition rate.
	local nextState =
		AnimationConfig.stateOf(state.Stance, state.Speed, state.IsSprinting, state.IsAirborne, state.IsClimbing)
	if nextState ~= currentState then
		fadeRate = 1 / math.max(AnimationConfig.fade(currentState, nextState), 0.01)
		currentState = nextState
	end

	-- Body-relative direction of travel.
	local fwd, side = 1, 0
	if root and state.Speed > 0.3 then
		local v = root.CFrame:VectorToObjectSpace(state.Velocity)
		fwd, side = -v.Z / state.Speed, v.X / state.Speed
	end

	local targets: { [string]: number } = {}
	local signs: { [string]: number } = {}
	local reference = 0
	if AnimationConfig.covers(currentState) then
		targets, signs, reference = targetsFor(currentState, state.Speed, fwd, side)
	end

	local blend = 1 - math.exp(-math.max(fadeRate, AnimationConfig.WeightBlend) * dt)
	for slot, track in tracks do
		if AnimationConfig.OneShots[slot] then
			continue
		end
		local goal = targets[slot] or 0
		local w = (weights[slot] or 0)
		w += (goal - w) * blend
		if goal == 0 and w < 0.01 then
			w = 0
		end
		weights[slot] = w
		if w > 0 then
			local rate = 1
			if reference > 0 then
				rate = math.clamp(state.Speed / reference, 0.3, 1.8)
			end
			rate *= signs[slot] or 1
			if not track.IsPlaying then
				track:Play(0, math.max(w, 0.01), rate)
			else
				track:AdjustWeight(math.max(w, 0.01), 0)
				track:AdjustSpeed(rate)
			end
		elseif track.IsPlaying then
			track:Stop(0)
		end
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
