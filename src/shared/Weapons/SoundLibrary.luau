--!strict
--[[
	SoundLibrary (ModuleScript, ReplicatedStorage.Shared.Weapons.SoundLibrary)

	Logical sound names -> SoundId. ALL IDS ARE EMPTY ON PURPOSE: we never invent
	asset IDs. Upload or pick sounds from the Creator Store, paste their
	"rbxassetid://<number>" here, and every weapon using that logical name starts
	playing it. Empty entries are silently skipped.

	Weapon definitions refer to these keys through def.audio, e.g.
	audio = { fire = "RifleFire", reload = "Reload" }.
]]

local SoundService = game:GetService("SoundService")

export type SoundEntry = { id: string, volume: number, pitch: number?, maxDistance: number? }

local SoundLibrary = {}

SoundLibrary.Sounds = {
	-- Firing
	RifleFire = { id = "", volume = 0.6 },
	SMGFire = { id = "", volume = 0.5 },
	PistolFire = { id = "", volume = 0.55 },
	ShotgunFire = { id = "", volume = 0.8 },
	SniperFire = { id = "", volume = 0.9, maxDistance = 1500 },
	LMGFire = { id = "", volume = 0.6 },
	LauncherFire = { id = "", volume = 0.7 },
	CannonFire = { id = "", volume = 0.9 },
	Charge = { id = "", volume = 0.5 },
	DryFire = { id = "", volume = 0.4 },
	-- Reloading / handling
	Reload = { id = "", volume = 0.5 },
	ShellInsert = { id = "", volume = 0.5 },
	BoltReload = { id = "", volume = 0.5 },
	Equip = { id = "", volume = 0.4 },
	-- Impacts
	Explosion = { id = "", volume = 1, maxDistance = 600 },
	Splash = { id = "", volume = 0.8 },
	ImpactFlesh = { id = "", volume = 0.5 },
	ImpactWorld = { id = "", volume = 0.4 },
	MeleeSwing = { id = "", volume = 0.5 },
	MeleeHit = { id = "", volume = 0.7 },
	-- Feedback (2D, local player only)
	Hitmarker = { id = "", volume = 0.5 },
	HeadshotMarker = { id = "", volume = 0.6 },
	KillConfirm = { id = "", volume = 0.7 },
	Medal = { id = "", volume = 0.6 },
	DamageTaken = { id = "", volume = 0.4 },
	-- Abilities
	AbilityImmune = { id = "", volume = 0.6 },
	AbilityPathogen = { id = "", volume = 0.6 },
} :: { [string]: SoundEntry }

-- Plays a sound at a part/attachment (3D) or as UI (2D) when parent is nil. No-op for empty ids.
function SoundLibrary.play(key: string?, parent: Instance?, pitchJitter: number?): Sound?
	if not key then
		return nil
	end
	local entry = SoundLibrary.Sounds[key]
	if not entry or entry.id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = entry.id
	sound.Volume = entry.volume
	sound.PlaybackSpeed = (entry.pitch or 1) * (1 + (math.random() - 0.5) * (pitchJitter or 0.08))
	sound.RollOffMaxDistance = entry.maxDistance or 400
	if parent then
		sound.Parent = parent
		sound:Play()
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	else
		SoundService:PlayLocalSound(sound)
		task.delay(5, function()
			sound:Destroy()
		end)
	end
	return sound
end

return SoundLibrary
