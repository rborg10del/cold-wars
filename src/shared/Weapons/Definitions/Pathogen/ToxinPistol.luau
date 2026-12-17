-- Pathogen secondary: 3-round burst sidearm. Same per-pull damage band as the Interferon Pistol
-- but spread over a burst (forgiving up close, worse at range).
return {
	id = "ToxinPistol",
	displayName = "Toxin Burst Pistol",
	faction = "Pathogen",
	slot = "Secondary",
	category = "Pistol",
	kind = "Hitscan",
	role = "Backup weapon; three-round bursts finish wounded targets.",
	description = "Squeezes three toxin needles from a venom gland per trigger pull.",
	counterplay = "Later rounds in a burst drift; 15 rounds = 5 bursts.",
	fire = { mode = "Burst", rpm = 180, burstCount = 3, burstRpm = 900 },
	ammo = { magazine = 15, reserve = 75, reloadTime = 1.6, emptyReloadTime = 1.9 },
	damage = { base = 18, head = 1.5, limb = 0.9, falloffStart = 25, falloffEnd = 70, minMultiplier = 0.6, maxRange = 220 },
	spread = { hip = 1.8, ads = 0.5, perShot = 0.35, max = 4, recovery = 14, moving = 0.8 },
	recoil = { vertical = 0.9, horizontal = 0.45, adsMultiplier = 0.7, recovery = 12, kick = 0.08 },
	handling = { moveSpeed = 1.0, adsMoveSpeed = 0.8, adsTime = 0.14, equipTime = 0.25 },
	ads = { fov = 70 },
	visual = {
		body = Color3.fromRGB(80, 60, 110),
		accent = Color3.fromRGB(160, 255, 60),
		glow = Color3.fromRGB(180, 255, 80),
		style = "Pistol",
	},
	audio = { fire = "PistolFire", reload = "Reload" },
}
