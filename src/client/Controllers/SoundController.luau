--!strict
--[[
	SoundController (ModuleScript, StarterPlayerScripts.Client.Controllers.SoundController)

	Plays foundation sounds from Shared/Config/SoundConfig. Every id is empty
	until real sounds are chosen, so every call is a cheap no-op until then.

	API:
		SoundController:Play(key, parent?): Sound?        -- 3D at parent, or 2D when parent is nil
		SoundController:Loop(key, parent): Sound?         -- looping 3D sound; caller stops/destroys it
		SoundController:Footstep(root, floorPart, stance, volumeScale?)
]]

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("SoundConfig"))

local SoundController = {
	Priority = 5,
}

local function make(entry: SoundConfig.SoundEntry): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = entry.id
	sound.Volume = entry.volume
	local jitter = entry.jitter or 0
	sound.PlaybackSpeed = (entry.pitch or 1) * (1 + (math.random() * 2 - 1) * jitter)
	sound.RollOffMaxDistance = entry.maxDistance or 300
	return sound
end

function SoundController:Has(key: string): boolean
	local entry = SoundConfig.Sounds[key]
	return entry ~= nil and entry.id ~= ""
end

function SoundController:Play(key: string, parent: Instance?, volumeScale: number?): Sound?
	local entry = SoundConfig.Sounds[key]
	if not entry or entry.id == "" then
		return nil
	end
	local sound = make(entry)
	sound.Volume *= volumeScale or 1
	if parent then
		sound.Parent = parent
		sound:Play()
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	else
		sound.Parent = SoundService
		SoundService:PlayLocalSound(sound)
		task.delay(10, function()
			sound:Destroy()
		end)
	end
	return sound
end

function SoundController:Loop(key: string, parent: Instance): Sound?
	local entry = SoundConfig.Sounds[key]
	if not entry or entry.id == "" then
		return nil
	end
	local sound = make(entry)
	sound.Looped = true
	sound.Parent = parent
	sound:Play()
	return sound
end

function SoundController:Footstep(root: BasePart, floor: BasePart?, stance: string, volumeScale: number?)
	local scale = (SoundConfig.StanceFootstepVolume[stance] or 1) * (volumeScale or 1)
	if scale <= 0 then
		return
	end
	self:Play(`Footstep{SoundConfig.surfaceOf(floor)}`, root, scale)
end

return SoundController
