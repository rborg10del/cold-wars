-- Immune primary: bolt-action sniper. Body shot + any follow-up kills; headshot one-shots.
-- Hits "opsonize" the target: they are outlined for the whole immune team for a few seconds.
return {
	id = "LeukocyteLance",
	displayName = "Leukocyte Lance (WBC Sniper)",
	faction = "Immune",
	slot = "Primary",
	category = "Sniper",
	kind = "Hitscan",
	role = "Long-range pick weapon; tags targets for teammates.",
	description = "Fires a dense immune-signal round that marks whatever it hits for the rest of the team.",
	counterplay = "Bright glint and tracer reveal the shooter; 1.3 s bolt cycle; poor hip-fire.",
	fire = { mode = "Semi", rpm = 46 },
	ammo = { magazine = 5, reserve = 25, reloadTime = 3.0, emptyReloadTime = 3.6 },
	damage = { base = 90, head = 2.0, limb = 0.8, falloffStart = 2000, falloffEnd = 2000, minMultiplier = 1, maxRange = 2000 },
	statusOnHit = { kind = "Opsonized", duration = 5 },
	spread = { hip = 7, ads = 0, perShot = 0, max = 7, recovery = 30, moving = 4 },
	recoil = { vertical = 6, horizontal = 0.8, adsMultiplier = 0.7, recovery = 5, kick = 0.4 },
	handling = { moveSpeed = 0.86, adsMoveSpeed = 0.42, adsTime = 0.36, equipTime = 0.7 },
	ads = { fov = 20, scoped = true, sway = 0.35 },
	visual = {
		body = Color3.fromRGB(236, 240, 246),
		accent = Color3.fromRGB(30, 90, 200),
		glow = Color3.fromRGB(150, 235, 255),
		tracerWidth = 0.18,
		style = "Sniper",
	},
	audio = { fire = "SniperFire", reload = "BoltReload" },
}
