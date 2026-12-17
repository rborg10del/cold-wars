-- Immune grenade: bouncing frag that bursts into a citrus shockwave and leaves a brief vitamin haze
-- that heals immune players and burns pathogens.
return {
	id = "VitaminCGrenade",
	displayName = "Vitamin C Grenade",
	faction = "Immune",
	slot = "Grenade",
	category = "Grenade",
	kind = "Throwable",
	role = "Flush campers out of cover; heals teammates in the haze.",
	description = "An over-pressurised citrus capsule. 2.2 s fuse, bounces twice.",
	counterplay = "Long fuse and bright colour give time to move out of the radius.",
	fire = { mode = "Semi", rpm = 50 },
	ammo = { magazine = 1, reserve = 1, reloadTime = 0 },
	projectile = {
		speed = 85,
		gravityScale = 1,
		radius = 0.6,
		fuse = 2.2,
		bounces = 99,
		bounceDamping = 0.4,
		explodeOnImpact = false,
		explosion = { radius = 16, damage = 100, minDamage = 15, selfDamageMultiplier = 0.5 },
		zone = { kind = "VitaminHaze", radius = 12, duration = 4, dps = 8, healAllies = 8 },
	},
	visual = {
		body = Color3.fromRGB(255, 170, 30),
		accent = Color3.fromRGB(255, 230, 90),
		glow = Color3.fromRGB(255, 200, 60),
		style = "Grenade",
	},
	audio = { explode = "Explosion" },
}
