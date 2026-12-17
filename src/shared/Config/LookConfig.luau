--!strict
--[[
	LookConfig (ModuleScript, ReplicatedStorage.Shared.Config.LookConfig)

	Art direction per stage: one "Look" = Lighting properties + post effects +
	smooth-Terrain material colours. Applied by MapService when a map returns
	`Look = "<id>"` (server-side Lighting/Terrain replicate to every client).

	Rules every look follows (docs/OVERHAUL_PLAN.md §1, §6):
	- Future lighting, low uniform Ambient: shape comes from local light pools and
	  the key light through openings, not from flat fill.
	- Atmosphere tinted with the organ's colour so distance fades INTO the body,
	  never into grey sky.
	- Bloom only catches emissive things (Threshold > 1): nerves, glands, vessels.
	- Grading: slight contrast and saturation, warm-to-cool split per stage.
	- Terrain colours: every stage recolours the same few materials:
	    Mud      wet floor tissue         Ground    wall tissue
	    Glacier  glossy wet membrane      Limestone bone / cartilage
	    Salt     crusted / dry skin       Slate     dense deep tissue
	    Sand     skin surface             Rock      hard keratin
	    Basalt   dark crevices            CrackedLava vascular tissue (glowing cracks)

	Tweak freely in Studio: change values here and replay; nothing else depends on them.
]]

export type Look = {
	Lighting: { [string]: any },
	Atmosphere: { [string]: any }?,
	Bloom: { [string]: any }?,
	Grade: { [string]: any }?,
	SunRays: { [string]: any }?,
	DepthOfField: { [string]: any }?,
	TerrainColors: { [string]: Color3 }?,
	Water: { [string]: any }?,
}

local LookConfig = {}

-- Properties every look starts from (so a look only lists what it changes).
LookConfig.Base = {
	Technology = Enum.Technology.Future,
	Brightness = 2.5,
	ExposureCompensation = 0,
	ShadowSoftness = 0.25,
	GlobalShadows = true,
	EnvironmentDiffuseScale = 1,
	EnvironmentSpecularScale = 1,
	GeographicLatitude = 41.7,
	ClockTime = 14,
	FogStart = 0,
	FogEnd = 100000,
} :: { [string]: any }

LookConfig.Looks = {
	-- Stage 2: inside the nasal cavity. Warm, wet, red. Daylight pours in through the
	-- nostril at +Z (sun low in the +Z sky), the deep end (-Z) falls into crimson haze.
	Nostril = {
		Lighting = {
			Ambient = Color3.fromRGB(92, 44, 52),
			OutdoorAmbient = Color3.fromRGB(150, 96, 96),
			Brightness = 3.2,
			ClockTime = 12, -- noon sun stands in the south (+Z) ...
			GeographicLatitude = 72, -- ... and low, so it shines in through the nostril
			ExposureCompensation = 0.25,
			ShadowSoftness = 0.35,
			EnvironmentSpecularScale = 1,
			ColorShift_Top = Color3.fromRGB(255, 214, 190),
			ColorShift_Bottom = Color3.fromRGB(120, 30, 40),
		},
		Atmosphere = {
			Density = 0.3,
			Offset = 0.1,
			Color = Color3.fromRGB(196, 92, 98),
			Decay = Color3.fromRGB(96, 24, 40),
			Glare = 0.15,
			Haze = 1.6,
		},
		Bloom = { Intensity = 0.65, Size = 30, Threshold = 1.15 },
		Grade = {
			Brightness = 0.02,
			Contrast = 0.16,
			Saturation = 0.12,
			TintColor = Color3.fromRGB(255, 236, 232),
		},
		SunRays = { Intensity = 0.06, Spread = 0.6 },
		DepthOfField = { FarIntensity = 0.12, FocusDistance = 140, InFocusRadius = 120, NearIntensity = 0 },
		TerrainColors = {
			Mud = Color3.fromRGB(150, 52, 64), -- wet mucosa floor
			Ground = Color3.fromRGB(176, 70, 80), -- wall tissue
			Glacier = Color3.fromRGB(226, 150, 150), -- glossy membrane sheen
			Limestone = Color3.fromRGB(232, 206, 186), -- nasal bone / cartilage ledges
			Slate = Color3.fromRGB(110, 34, 48), -- deep tissue
			Salt = Color3.fromRGB(236, 200, 186), -- dry crust near the nostril
			Basalt = Color3.fromRGB(70, 18, 30), -- crevices
			CrackedLava = Color3.fromRGB(120, 28, 40), -- vascular patches
			Sand = Color3.fromRGB(214, 150, 132),
			Rock = Color3.fromRGB(90, 60, 50),
		},
	},
	-- Stage 1: on the skin of the giant face, open sky. Warm late-afternoon sun from the
	-- attackers' side throws long shadows off hairs, ridges and the nose; skin-pink haze.
	Face = {
		Lighting = {
			Ambient = Color3.fromRGB(70, 50, 52),
			OutdoorAmbient = Color3.fromRGB(150, 118, 112),
			Brightness = 3,
			ClockTime = 16.2,
			GeographicLatitude = 35,
			ExposureCompensation = 0.1,
			ShadowSoftness = 0.2,
			ColorShift_Top = Color3.fromRGB(255, 220, 196),
			ColorShift_Bottom = Color3.fromRGB(110, 60, 60),
		},
		Atmosphere = {
			Density = 0.27,
			Offset = 0.25,
			Color = Color3.fromRGB(236, 196, 184),
			Decay = Color3.fromRGB(150, 96, 96),
			Glare = 0.4,
			Haze = 1.2,
		},
		Bloom = { Intensity = 0.5, Size = 28, Threshold = 1.2 },
		Grade = {
			Brightness = 0.01,
			Contrast = 0.14,
			Saturation = 0.08,
			TintColor = Color3.fromRGB(255, 240, 232),
		},
		SunRays = { Intensity = 0.08, Spread = 0.5 },
		DepthOfField = { FarIntensity = 0.1, FocusDistance = 160, InFocusRadius = 160, NearIntensity = 0 },
		TerrainColors = {
			Sand = Color3.fromRGB(226, 166, 146), -- skin
			Salt = Color3.fromRGB(244, 214, 200), -- dry flakes
			Ground = Color3.fromRGB(206, 132, 120), -- ruddy skin, ledges
			Mud = Color3.fromRGB(176, 64, 70), -- lip
			Glacier = Color3.fromRGB(236, 176, 156), -- oily sheen on the nose
			Basalt = Color3.fromRGB(96, 58, 48), -- pores, the mole
			Slate = Color3.fromRGB(150, 60, 70), -- inside the nostrils
		},
	},
} :: { [string]: Look }

function LookConfig.get(id: string?): Look?
	return if id then LookConfig.Looks[id] else nil
end

return LookConfig
