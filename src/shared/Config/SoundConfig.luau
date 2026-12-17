--!strict
--[[
	SoundConfig (ModuleScript, ReplicatedStorage.Shared.Config.SoundConfig)

	Foundation sounds (movement, match, UI, ambience). Weapon sounds live in
	Shared/Weapons/SoundLibrary (weapons thread).

	ALL IDS ARE EMPTY ON PURPOSE: never invent asset ids. Pick or upload sounds,
	paste "rbxassetid://<number>" into `id`, and the hook starts playing it.
	Empty entries are skipped silently. Played by the client SoundController.

	Footsteps: the surface comes from the floor part's attribute "Surface"
	("Tissue" | "Mucus" | "Hard"), else from SurfaceByMaterial, else "Tissue".
]]

export type SoundEntry = {
	id: string,
	volume: number,
	pitch: number?,
	jitter: number?, -- random pitch +/- fraction
	maxDistance: number?, -- 3D roll-off distance (studs)
	followBreath: boolean?, -- ambience bed whose volume rides the host's breathing cycle
}

local SoundConfig = {}

SoundConfig.Sounds = {
	-- Movement (3D, every body)
	FootstepTissue = { id = "", volume = 0.35, jitter = 0.12, maxDistance = 90 },
	FootstepMucus = { id = "", volume = 0.4, jitter = 0.12, maxDistance = 90 },
	FootstepHard = { id = "", volume = 0.35, jitter = 0.12, maxDistance = 100 },
	Land = { id = "", volume = 0.5, jitter = 0.08, maxDistance = 120 },
	SlideLoop = { id = "", volume = 0.45, maxDistance = 100 },
	Mantle = { id = "", volume = 0.4, jitter = 0.08, maxDistance = 60 },
	-- Match / HUD (2D, local)
	StageStart = { id = "", volume = 0.7 },
	StageTransition = { id = "", volume = 0.8 }, -- breach tunnel whoosh (TransitionController)
	ObjectiveCaptured = { id = "", volume = 0.7 },
	ObjectiveLost = { id = "", volume = 0.7 },
	WaveCleared = { id = "", volume = 0.6 },
	Victory = { id = "", volume = 0.8 },
	Defeat = { id = "", volume = 0.8 },
	XpGain = { id = "", volume = 0.35 },
	LevelUp = { id = "", volume = 0.7 },
	UIClick = { id = "", volume = 0.4 },
	-- Ambience (2D, local)
	HeartbeatThump = { id = "", volume = 0.25 },
	Flatline = { id = "", volume = 0.8 },
	-- Ambience beds (2D loops, crossfaded per map by AmbienceController; see SoundConfig.Ambience).
	-- Suggested Creator Store searches are in docs/SOUNDS.md.
	AmbienceBodyHum = { id = "", volume = 0.25 }, -- low internal rumble, every map unless overridden
	AmbienceBloodFlow = { id = "", volume = 0.3 }, -- whooshing blood stream (lobby artery, Brain vessels)
	AmbienceOutdoorWind = { id = "", volume = 0.3 }, -- open air over the skin / face
	AmbienceCavern = { id = "", volume = 0.3 }, -- wet cave drips and echoes (nostril)
	AmbienceBreathing = { id = "", volume = 0.35, followBreath = true }, -- slow inhale/exhale, volume rides the breath cycle
	AmbienceNeural = { id = "", volume = 0.25 }, -- electric crackle / synapse buzz (Brain)
} :: { [string]: SoundEntry }

-- Ambience beds per map module name (workspace.Map attribute "MapName"). Missing maps use Default.
-- Layers with an empty id are skipped, so this works before any sound is chosen.
SoundConfig.Ambience = {
	Default = { "AmbienceBodyHum" },
	VesselHub = { "AmbienceBodyHum", "AmbienceBloodFlow" },
	ProvingGrounds = { "AmbienceBodyHum" },
	NoseStage = { "AmbienceOutdoorWind", "AmbienceBreathing" },
	NostrilStage = { "AmbienceCavern", "AmbienceBreathing", "AmbienceBodyHum" },
	LungStage = { "AmbienceBreathing", "AmbienceBodyHum" },
	SkinStage = { "AmbienceOutdoorWind" },
	BrainStage = { "AmbienceNeural", "AmbienceBloodFlow", "AmbienceBodyHum" },
} :: { [string]: { string } }
SoundConfig.AmbienceFadeTime = 2.5 -- seconds to crossfade beds when the map changes

SoundConfig.SurfaceByMaterial = {
	[Enum.Material.Slate] = "Hard",
	[Enum.Material.Concrete] = "Hard",
	[Enum.Material.Rock] = "Hard",
	[Enum.Material.Basalt] = "Hard",
	[Enum.Material.Marble] = "Hard",
	[Enum.Material.Metal] = "Hard",
	[Enum.Material.Glass] = "Hard",
} :: { [Enum.Material]: string }

-- Floor parts slower than this (attribute SpeedMultiplier) count as mucus.
SoundConfig.MucusBelowSpeedMultiplier = 0.95
-- Footsteps: only bodies within this distance of the camera; minimum speed.
SoundConfig.FootstepRange = 110
SoundConfig.FootstepMinSpeed = 4
-- Crouch/prone steps are quieter.
SoundConfig.StanceFootstepVolume = { Stand = 1, Crouch = 0.45, Prone = 0.25, Slide = 0 } :: { [string]: number }
-- Heartbeat thump plays only when the heart rate is at least this (BPM), i.e. danger in Survival.
SoundConfig.HeartbeatThumpMinBpm = 95

function SoundConfig.surfaceOf(part: BasePart?): string
	if not part then
		return "Tissue"
	end
	local tagged = part:GetAttribute("Surface")
	if type(tagged) == "string" then
		return tagged
	end
	local multiplier = part:GetAttribute("SpeedMultiplier")
	if type(multiplier) == "number" and multiplier < SoundConfig.MucusBelowSpeedMultiplier then
		return "Mucus"
	end
	return SoundConfig.SurfaceByMaterial[part.Material] or "Tissue"
end

return SoundConfig
