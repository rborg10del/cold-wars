-- Pathogen grenade: small blast, then a vision-blocking toxic cloud that damages immune players inside.
-- Less burst than the Vitamin C Grenade, far more area denial.
return {
	id = "ToxicGrenade",
	displayName = "Toxic Grenade",
	faction = "Pathogen",
	slot = "Grenade",
	category = "Grenade",
	kind = "Throwable",
	role = "Area denial and smoke cover for pushes.",
	description = "A ruptured toxin sac. 1.8 s fuse, then an 8 s purple-green cloud.",
	counterplay = "Low blast damage; cloud damage is slow enough to walk through if you must.",
	fire = { mode = "Semi", rpm = 50 },
	ammo = { magazine = 1, reserve = 1, reloadTime = 0 },
	projectile = {
		speed = 85,
		gravityScale = 1,
		radius = 0.6,
		fuse = 1.8,
		bounces = 99,
		bounceDamping = 0.35,
		explodeOnImpact = false,
		explosion = { radius = 10, damage = 35, minDamage = 10, selfDamageMultiplier = 0.3 },
		zone = { kind = "ToxicCloud", radius = 14, duration = 8, dps = 12, blocksVision = true },
	},
	visual = {
		body = Color3.fromRGB(110, 60, 140),
		accent = Color3.fromRGB(150, 255, 60),
		glow = Color3.fromRGB(170, 255, 80),
		style = "Grenade",
	},
	audio = { explode = "Explosion" },
}
