-- Pathogen primary: faster-cycling sniper with lower body damage that injects a heavy viral load
-- (damage over time). Headshot still one-shots. Body shot + DoT nearly kills on its own.
return {
	id = "ViralSniper",
	displayName = "Viral Sniper Rifle",
	faction = "Pathogen",
	slot = "Primary",
	category = "Sniper",
	kind = "Hitscan",
	role = "Long-range harassment; wounds force defenders to fall back and heal.",
	description = "A long proboscis barrel that injects a concentrated viral payload.",
	counterplay = "Viral load can be out-healed; smaller 6-round magazine reloads slowly.",
	fire = { mode = "Semi", rpm = 56 },
	ammo = { magazine = 6, reserve = 24, reloadTime = 3.2, emptyReloadTime = 3.8 },
	damage = { base = 78, head = 2.3, limb = 0.8, falloffStart = 2000, falloffEnd = 2000, minMultiplier = 1, maxRange = 2000 },
	statusOnHit = { kind = "ViralLoad", duration = 3 },
	spread = { hip = 7, ads = 0, perShot = 0, max = 7, recovery = 30, moving = 4 },
	recoil = { vertical = 5.5, horizontal = 1.0, adsMultiplier = 0.7, recovery = 5.5, kick = 0.38 },
	handling = { moveSpeed = 0.87, adsMoveSpeed = 0.42, adsTime = 0.34, equipTime = 0.7 },
	ads = { fov = 22, scoped = true, sway = 0.4 },
	visual = {
		body = Color3.fromRGB(110, 50, 140),
		accent = Color3.fromRGB(90, 170, 60),
		glow = Color3.fromRGB(230, 80, 255),
		tracerWidth = 0.18,
		style = "Sniper",
	},
	audio = { fire = "SniperFire", reload = "BoltReload" },
}
