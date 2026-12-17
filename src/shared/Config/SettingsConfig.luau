--!strict
--[[
	SettingsConfig (ModuleScript, ReplicatedStorage.Shared.Config.SettingsConfig)

	Player settings shown in the settings panel (SettingsController, key P or the
	gear button) and saved in the profile (ProfileService, remote SaveSettings).
	The server publishes the saved values as player attributes "Setting_<Id>".
	Other systems read live values through SettingsController:Get(id) and
	SettingsController.Changed(id, value). AimSensitivity is applied by the
	weapons system (multiplier while aiming down sights).
]]

export type Setting = {
	Id: string,
	Label: string,
	Kind: "Slider" | "Toggle",
	Default: number | boolean,
	Min: number?,
	Max: number?,
	Step: number?,
	Format: string?, -- string.format pattern for slider values
	Choices: { string }?, -- slider shown as named choices (value 1..#Choices)
}

local SettingsConfig = {}

SettingsConfig.List = {
	{ Id = "LookSensitivity", Label = "Look sensitivity", Kind = "Slider", Default = 1, Min = 0.2, Max = 3, Step = 0.05, Format = "%.2fx" },
	{ Id = "AimSensitivity", Label = "Aim (ADS) sensitivity", Kind = "Slider", Default = 1, Min = 0.2, Max = 2, Step = 0.05, Format = "%.2fx" },
	{ Id = "FieldOfView", Label = "Field of view", Kind = "Slider", Default = 80, Min = 70, Max = 100, Step = 1, Format = "%d°" },
	{ Id = "CameraBob", Label = "Camera bob", Kind = "Slider", Default = 1, Min = 0, Max = 1, Step = 0.1, Format = "%d%%" },
	{ Id = "AmbientParticles", Label = "Floating particles", Kind = "Toggle", Default = true },
	{ Id = "HeartbeatPulse", Label = "Heartbeat light pulse", Kind = "Toggle", Default = true },
	{ Id = "AmbienceVolume", Label = "Ambience volume", Kind = "Slider", Default = 1, Min = 0, Max = 1, Step = 0.1, Format = "%.1f" },
	{ Id = "StageCinematics", Label = "Stage breach + flyover cinematics", Kind = "Toggle", Default = true },
	-- weapons thread (client/Weapons/DamageNumbers)
	{ Id = "DamageNumbers", Label = "Floating damage numbers", Kind = "Toggle", Default = false },
	{ Id = "EnemyOutline", Label = "High-contrast enemy outline", Kind = "Toggle", Default = false },
	{ Id = "CrosshairColor", Label = "Crosshair color", Kind = "Slider", Default = 1, Min = 1, Max = 5, Step = 1, Choices = { "White", "Green", "Cyan", "Yellow", "Magenta" } },
	{ Id = "CrosshairSize", Label = "Crosshair size", Kind = "Slider", Default = 1, Min = 0.5, Max = 2, Step = 0.1, Format = "%.1fx" },
	{ Id = "CrosshairOpacity", Label = "Crosshair opacity", Kind = "Slider", Default = 1, Min = 0.2, Max = 1, Step = 0.1, Format = "%.1f" },
	{ Id = "CrosshairDot", Label = "Crosshair center dot", Kind = "Toggle", Default = true },
} :: { Setting }

local byId: { [string]: Setting } = {}
for _, setting in SettingsConfig.List do
	byId[setting.Id] = setting
end
SettingsConfig.ById = byId

-- Minimum seconds between SaveSettings requests the server accepts.
SettingsConfig.SaveInterval = 1
-- Client waits this long after the last change before sending.
SettingsConfig.SaveDebounce = 1.2 -- longer than SaveInterval so no save is dropped

-- Returns a valid value for the setting or nil (unknown id / wrong type). Sliders are clamped and snapped.
function SettingsConfig.sanitize(id: string, value: any): (number | boolean)?
	local setting = byId[id]
	if not setting then
		return nil
	end
	if setting.Kind == "Toggle" then
		return if type(value) == "boolean" then value else nil
	end
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local min, max, step = setting.Min or 0, setting.Max or 1, setting.Step or 0.01
	local snapped = min + math.floor((math.clamp(value, min, max) - min) / step + 0.5) * step
	return math.clamp(snapped, min, max)
end

-- Displays a slider value (CameraBob shows as a percentage).
function SettingsConfig.display(setting: Setting, value: number | boolean): string
	if type(value) == "boolean" then
		return if value then "ON" else "OFF"
	end
	if setting.Choices then
		return setting.Choices[math.clamp(math.floor(value + 0.5), 1, #setting.Choices)]
	end
	if setting.Id == "CameraBob" then
		return string.format(setting.Format or "%d%%", math.floor(value * 100 + 0.5))
	end
	if setting.Format == "%d°" then
		return string.format("%d°", math.floor(value + 0.5))
	end
	return string.format(setting.Format or "%.2f", value)
end

return SettingsConfig
