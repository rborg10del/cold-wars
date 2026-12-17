--!strict
--[[
	AmbienceConfig (ModuleScript, ReplicatedStorage.Shared.Config.AmbienceConfig)

	Per-map atmosphere layered on top of each map's own Lighting/Atmosphere/
	Bloom/ColorCorrection (set by the map module through MapService):
	- Motes: floating particles in a box that follows the camera (client).
	- Heartbeat: the host's pulse. A lub-dub envelope drives a light brightness /
	  tint pulse (client) and every part tagged Pulse with PulseSync = true.
	  In Survival the BPM climbs as HostVitality drops.
	- Veins: glowing blood vessels laid on walkable surfaces when the map loads
	  (server, MapService → MapKit.surfaceVeins). Decorative only: CanCollide,
	  CanQuery and CanTouch are false.
	Keys are map module names (MapService:Load name).
]]

export type MapAmbience = {
	MoteColor: Color3,
	MoteRate: number, -- particles/s inside the camera box
	MoteSize: number,
	MoteSpeed: number,
	MoteLightEmission: number,
	MoteTransparency: number,
	Bpm: number,
	PulseBrightness: number, -- ColorCorrection brightness added at the peak of a beat
	PulseTint: Color3, -- tint at the peak of a beat (lerped from white)
	PulseTintAmount: number,
	VeinColor: Color3,
	VeinCount: number, -- vessels laid on the map (each is several segments)
	VeinRayTop: number?, -- Y the downward vein rays start from (below any roof); default: above the map
	Vista: string?, -- giant out-of-bounds scenery: "Hairs" | "Gyri" (MapKit.vista)
	BreathRate: number?, -- host breaths per minute (nil = no breathing cycle on this map)
	BreathWind: Vector3?, -- mote acceleration at full inhale; exhale reverses it
	VistaColor: Color3?,
	VistaAccent: Color3?,
}

local AmbienceConfig = {}

AmbienceConfig.Default = {
	MoteColor = Color3.fromRGB(255, 235, 230),
	MoteRate = 6,
	MoteSize = 0.25,
	MoteSpeed = 0.6,
	MoteLightEmission = 0.2,
	MoteTransparency = 0.55,
	Bpm = 64,
	PulseBrightness = 0.015,
	PulseTint = Color3.fromRGB(255, 225, 225),
	PulseTintAmount = 0.2,
	VeinColor = Color3.fromRGB(170, 40, 50),
	VeinCount = 0,
} :: MapAmbience

AmbienceConfig.Maps = {
	ProvingGrounds = {
		MoteColor = Color3.fromRGB(230, 240, 255),
		MoteRate = 4,
		MoteSize = 0.2,
		MoteSpeed = 0.5,
		MoteLightEmission = 0.1,
		MoteTransparency = 0.6,
		Bpm = 60,
		PulseBrightness = 0,
		PulseTint = Color3.new(1, 1, 1),
		PulseTintAmount = 0,
		VeinColor = Color3.fromRGB(170, 40, 50),
		VeinCount = 0,
	},
	VesselHub = {
		-- Lobby inside an artery: plasma motes, a calm resting heartbeat, red light pulse.
		MoteColor = Color3.fromRGB(255, 150, 160),
		MoteRate = 6,
		MoteSize = 0.3,
		MoteSpeed = 1.2,
		MoteLightEmission = 0.4,
		MoteTransparency = 0.5,
		Bpm = 66,
		PulseBrightness = 0.03,
		PulseTint = Color3.fromRGB(255, 190, 195),
		PulseTintAmount = 0.35,
		VeinColor = Color3.fromRGB(220, 50, 70),
		VeinCount = 6,
	},
	SkinStage = {
		-- Warm, sunlit dermis: drifting dead-skin flakes, slow heartbeat, red capillaries.
		MoteColor = Color3.fromRGB(255, 225, 205),
		MoteRate = 14,
		MoteSize = 0.35,
		MoteSpeed = 0.8,
		MoteLightEmission = 0.25,
		MoteTransparency = 0.45,
		Bpm = 66,
		PulseBrightness = 0.02,
		PulseTint = Color3.fromRGB(255, 210, 205),
		PulseTintAmount = 0.25,
		VeinColor = Color3.fromRGB(200, 45, 60),
		VeinCount = 70,
		Vista = "Hairs",
		VistaColor = Color3.fromRGB(70, 46, 34), -- hair shafts
		VistaAccent = Color3.fromRGB(214, 140, 126), -- skin mounds
	},
	NostrilStage = {
		-- Humid nasal cavity: dust, pollen and droplets carried on the breath, faster pulse.
		-- Terrain stage: no surface veins (vessels are placed by the map), breathing on.
		MoteColor = Color3.fromRGB(240, 226, 200),
		MoteRate = 30,
		MoteSize = 0.3,
		MoteSpeed = 1.2,
		MoteLightEmission = 0.35,
		MoteTransparency = 0.4,
		Bpm = 72,
		PulseBrightness = 0.02,
		PulseTint = Color3.fromRGB(255, 200, 200),
		PulseTintAmount = 0.3,
		VeinColor = Color3.fromRGB(190, 35, 70),
		VeinCount = 0,
		BreathRate = 12, -- breaths per minute
		BreathWind = Vector3.new(0, 0.6, -9), -- mote acceleration at full inhale (toward the throat, −Z)
	},
	NoseStage = {
		-- On the face: floating skin flakes and dust in warm air, calm heartbeat, breathing
		-- gusts out of the nostrils (exhale pushes motes toward the attackers, +Z).
		MoteColor = Color3.fromRGB(255, 236, 220),
		MoteRate = 16,
		MoteSize = 0.35,
		MoteSpeed = 0.8,
		MoteLightEmission = 0.2,
		MoteTransparency = 0.45,
		Bpm = 64,
		PulseBrightness = 0.012,
		PulseTint = Color3.fromRGB(255, 214, 205),
		PulseTintAmount = 0.2,
		VeinColor = Color3.fromRGB(200, 45, 60),
		VeinCount = 0,
		BreathRate = 12,
		BreathWind = Vector3.new(0, 0.4, -7), -- inhale draws toward the nostrils (−Z)
	},
	LungStage = {
		-- Inside the lungs: bright oxygen motes rushing in and out with deep breaths.
		MoteColor = Color3.fromRGB(210, 236, 255),
		MoteRate = 32,
		MoteSize = 0.25,
		MoteSpeed = 1.4,
		MoteLightEmission = 0.6,
		MoteTransparency = 0.35,
		Bpm = 80,
		PulseBrightness = 0.02,
		PulseTint = Color3.fromRGB(255, 210, 220),
		PulseTintAmount = 0.25,
		VeinColor = Color3.fromRGB(200, 40, 60),
		VeinCount = 0,
		BreathRate = 14,
		BreathWind = Vector3.new(0, 0.3, -12), -- inhale pulls deep into the lung (−Z)
	},
	BrainStage = {
		-- Neural tissue: glowing violet/cyan sparks, strong heartbeat glow.
		MoteColor = Color3.fromRGB(190, 170, 255),
		MoteRate = 20,
		MoteSize = 0.22,
		MoteSpeed = 1.1,
		MoteLightEmission = 0.9,
		MoteTransparency = 0.3,
		Bpm = 78,
		PulseBrightness = 0.035,
		PulseTint = Color3.fromRGB(230, 200, 255),
		PulseTintAmount = 0.35,
		VeinColor = Color3.fromRGB(150, 60, 220),
		VeinCount = 60,
		Vista = "Gyri",
		VistaColor = Color3.fromRGB(190, 140, 165), -- grey-pink cortex folds
		VistaAccent = Color3.fromRGB(110, 70, 105), -- deep sulci
	},
} :: { [string]: MapAmbience }

-- Camera mote box (studs) and how high above the camera it is centered.
AmbienceConfig.MoteBox = Vector3.new(70, 36, 70)
AmbienceConfig.MoteLifetime = NumberRange.new(5, 9)

-- Survival: heart rate rises as HostVitality falls (linear from Bpm at full to this at 0).
AmbienceConfig.CriticalBpm = 150
AmbienceConfig.CriticalTint = Color3.fromRGB(255, 120, 120)

-- Vista ring: distance beyond the playable bounds and piece count.
AmbienceConfig.Vista = {
	RingPadding = 180, -- studs beyond the playable half-extent
	RingSpread = 260, -- random extra distance
	Count = 16,
}

-- Veins: segment length range, segments per vessel, thickness, max slope (normal.Y).
AmbienceConfig.Vein = {
	SegmentLength = NumberRange.new(4, 9),
	Segments = 5,
	Thickness = 0.45,
	Width = 0.9,
	MinNormalY = 0.75,
	MaxStep = 1.5, -- a segment ends if the surface height jumps more than this
	PulseScale = 0.18,
}

function AmbienceConfig.get(mapName: string?): MapAmbience
	return (mapName and AmbienceConfig.Maps[mapName]) or AmbienceConfig.Default
end

-- Lub-dub envelope for a beat phase in [0, 1): sharp "lub" then softer "dub".
function AmbienceConfig.beat(x: number): number
	local lub = if x < 0.04 then x / 0.04 elseif x < 0.18 then 1 - (x - 0.04) / 0.14 else 0
	local d = math.abs(x - 0.34)
	local dub = if d < 0.1 then (1 - d / 0.1) * 0.6 else 0
	return math.max(lub, dub)
end

return AmbienceConfig
