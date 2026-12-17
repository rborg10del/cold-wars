--!strict
--[[
	AmbienceController (ModuleScript, StarterPlayerScripts.Client.Controllers.AmbienceController)

	Client-only atmosphere on top of each map's Lighting (see Shared/Config/AmbienceConfig):
	- Floating motes in a box that follows the camera (one local part + emitter).
	- The host's heartbeat: a lub-dub envelope that pulses a local
	  ColorCorrectionEffect and drives every Pulse part with PulseSync = true
	  (EnvironmentController reads GetHeartbeat()). In Survival the heart rate
	  rises as ReplicatedStorage.Match.HostVitality falls.
	The current map comes from the "MapName" attribute on workspace.Map
	(set by MapService:Load).

	- The host's breathing (maps with BreathRate): a slow inhale/exhale cycle that pushes
	  the motes toward the throat and back. BackdropController swells the chamber with it.

	API:
		AmbienceController:GetHeartbeat(): number  -- 0..1 envelope, peaks on each beat
		AmbienceController:GetBreath(): number     -- -1..1, + while inhaling (0 on maps without breathing)
		AmbienceController:SetMotesEnabled(bool), :SetPulseEnabled(bool)  -- player settings
		AmbienceController:SetAmbienceVolume(0..1)                        -- player setting

	- Ambience sound beds: SoundConfig.Ambience[mapName] lists looping 2D layers, crossfaded
	  over SoundConfig.AmbienceFadeTime when the map changes, all in the SoundGroup
	  SoundService.Ambience (volume = the AmbienceVolume setting). Layers with
	  followBreath ride the breathing cycle. Empty ids are skipped.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AmbienceConfig = require(Shared.Config.AmbienceConfig)
local SoundConfig = require(Shared.Config.SoundConfig)
local Loader = require(Shared.Util.Loader)

local AmbienceController = {
	Priority = 58,
}

local current: AmbienceConfig.MapAmbience = AmbienceConfig.Default
local beatPhase = 0
local envelope = 0
local breathPhase = 0
local breath = 0
local moteBox: Part
local emitter: ParticleEmitter
local grade: ColorCorrectionEffect

local motesEnabled = true
local pulseEnabled = true

-- Ambience beds: key -> { sound, base volume, followBreath }
type Bed = { sound: Sound, volume: number, followBreath: boolean }
local beds: { [string]: Bed } = {}
local ambienceGroup: SoundGroup? = nil

local function getAmbienceGroup(): SoundGroup
	if not ambienceGroup then
		local group = Instance.new("SoundGroup")
		group.Name = "Ambience"
		group.Volume = 1
		group.Parent = SoundService
		ambienceGroup = group
	end
	return ambienceGroup :: SoundGroup
end

local function fadeTo(sound: Sound, volume: number, destroyAfter: boolean)
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(SoundConfig.AmbienceFadeTime, Enum.EasingStyle.Sine),
		{ Volume = volume }
	)
	tween:Play()
	if destroyAfter then
		tween.Completed:Once(function()
			sound:Destroy()
		end)
	end
end

local function applyBeds(mapName: string?)
	local layers = (mapName and SoundConfig.Ambience[mapName]) or SoundConfig.Ambience.Default
	local wanted: { [string]: boolean } = {}
	for _, key in layers do
		local entry = SoundConfig.Sounds[key]
		if entry and entry.id ~= "" then
			wanted[key] = true
		end
	end
	for key, bed in beds do
		if not wanted[key] then
			beds[key] = nil
			fadeTo(bed.sound, 0, true)
		end
	end
	for key in wanted do
		if beds[key] then
			continue
		end
		local entry = SoundConfig.Sounds[key]
		local sound = Instance.new("Sound")
		sound.Name = key
		sound.SoundId = entry.id
		sound.Looped = true
		sound.Volume = 0
		sound.PlaybackSpeed = entry.pitch or 1
		sound.SoundGroup = getAmbienceGroup()
		sound.Parent = getAmbienceGroup()
		sound:Play()
		beds[key] = { sound = sound, volume = entry.volume, followBreath = entry.followBreath == true }
		fadeTo(sound, entry.volume, false)
	end
end

function AmbienceController:GetHeartbeat(): number
	return envelope
end

function AmbienceController:GetBreath(): number
	return breath
end

-- Player settings: floating motes and the heartbeat light pulse (motion/flash sensitive players).
function AmbienceController:SetMotesEnabled(enabled: boolean)
	motesEnabled = enabled
	if emitter then
		emitter.Enabled = enabled
		if not enabled then
			emitter:Clear()
		end
	end
end

function AmbienceController:SetAmbienceVolume(volume: number)
	getAmbienceGroup().Volume = math.clamp(volume, 0, 1)
end

function AmbienceController:SetPulseEnabled(enabled: boolean)
	pulseEnabled = enabled
end

local function applyMap(mapName: string?)
	current = AmbienceConfig.get(mapName)
	emitter.Color = ColorSequence.new(current.MoteColor)
	emitter.Rate = current.MoteRate
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, current.MoteSize),
		NumberSequenceKeypoint.new(0.8, current.MoteSize),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Speed = NumberRange.new(current.MoteSpeed * 0.4, current.MoteSpeed)
	emitter.LightEmission = current.MoteLightEmission
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, current.MoteTransparency),
		NumberSequenceKeypoint.new(0.8, current.MoteTransparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter:Clear()
	applyBeds(mapName)
end

local function currentBpm(): (number, number)
	local match = ReplicatedStorage:FindFirstChild("Match")
	if match and match:GetAttribute("Mode") == "Survival" then
		local vitality = match:GetAttribute("HostVitality")
		local maxVitality = match:GetAttribute("HostVitalityMax")
		if type(vitality) == "number" and type(maxVitality) == "number" and maxVitality > 0 then
			local health = math.clamp(vitality / maxVitality, 0, 1)
			return current.Bpm + (AmbienceConfig.CriticalBpm - current.Bpm) * (1 - health), 1 - health
		end
	end
	return current.Bpm, 0
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	moteBox.CFrame = CFrame.new(camera.CFrame.Position)

	local bpm, danger = currentBpm()
	local nextPhase = beatPhase + dt * bpm / 60
	if nextPhase >= 1 and bpm >= SoundConfig.HeartbeatThumpMinBpm then
		Loader.get("SoundController"):Play("HeartbeatThump", nil, 0.5 + danger * 0.5)
	end
	beatPhase = nextPhase % 1
	envelope = AmbienceConfig.beat(beatPhase)

	local tintAmount = current.PulseTintAmount * envelope
	local tint = Color3.new(1, 1, 1):Lerp(current.PulseTint, tintAmount)
	if danger > 0 then
		tint = tint:Lerp(AmbienceConfig.CriticalTint, danger * (0.25 + 0.35 * envelope))
	end
	if not pulseEnabled then
		tint = Color3.new(1, 1, 1):Lerp(AmbienceConfig.CriticalTint, danger * 0.25)
	end
	-- Breathing: inhale is a little longer and softer than the exhale.
	if current.BreathRate then
		breathPhase = (breathPhase + dt * current.BreathRate / 60) % 1
		local x = breathPhase
		breath = if x < 0.45 then math.sin(x / 0.45 * math.pi) else -math.sin((x - 0.45) / 0.55 * math.pi) * 0.8
		emitter.Acceleration = (current.BreathWind or Vector3.zero) * breath
	elseif breath ~= 0 then
		breath = 0
		emitter.Acceleration = Vector3.zero
	end

	for _, bed in beds do
		if bed.followBreath and bed.sound.Volume > 0 then
			-- louder on the inhale peak and the exhale trough, quiet between
			bed.sound.Volume = bed.volume * (0.35 + 0.65 * math.abs(breath))
		end
	end

	grade.TintColor = tint
	grade.Brightness = if pulseEnabled then current.PulseBrightness * envelope * (1 + danger) else 0
end

function AmbienceController:Start()
	moteBox = Instance.new("Part")
	moteBox.Name = "AmbienceMotes"
	moteBox.Anchored = true
	moteBox.CanCollide = false
	moteBox.CanQuery = false
	moteBox.CanTouch = false
	moteBox.CastShadow = false
	moteBox.Transparency = 1
	moteBox.Size = AmbienceConfig.MoteBox
	moteBox.Parent = workspace.CurrentCamera

	emitter = Instance.new("ParticleEmitter")
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Lifetime = AmbienceConfig.MoteLifetime
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.RotSpeed = NumberRange.new(-30, 30)
	emitter.Drag = 0.5
	emitter.LockedToPart = false
	emitter.Enabled = motesEnabled
	emitter.Parent = moteBox

	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "AmbienceHeartbeat"
	grade.Parent = Lighting

	applyMap(nil)
	local function watch(map: Instance)
		applyMap(map:GetAttribute("MapName") :: string?)
		map:GetAttributeChangedSignal("MapName"):Connect(function()
			applyMap(map:GetAttribute("MapName") :: string?)
		end)
	end
	local map = workspace:FindFirstChild("Map")
	if map then
		watch(map)
	else
		local connection: RBXScriptConnection
		connection = workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == "Map" and child:IsA("Folder") then
				connection:Disconnect()
				watch(child)
			end
		end)
	end

	-- The camera can be replaced (e.g. on respawn); keep the mote box under the current one.
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if workspace.CurrentCamera then
			moteBox.Parent = workspace.CurrentCamera
		end
	end)

	RunService.RenderStepped:Connect(step)
end

return AmbienceController
