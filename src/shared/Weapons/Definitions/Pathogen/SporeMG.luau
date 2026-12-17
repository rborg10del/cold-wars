-- Pathogen primary: high-capacity spore spray. Lower damage than the Antibody MG but hits slow the
-- victim briefly (spores clog movement), making it the better suppression tool.
return {
	id = "SporeMG",
	displayName = "Spore Machine Gun",
	faction = "Pathogen",
	slot = "Primary",
	category = "LMG",
	kind = "Hitscan",
	role = "Sustained suppression; slows defenders so teammates can push.",
	description = "A fungal sac feeds an endless stream of spores through a ribbed barrel.",
	counterplay = "Low per-hit damage and wide hip spread; 5.5 s reload.",
	fire = { mode = "Auto", rpm = 840 },
	ammo = { magazine = 120, reserve = 240, reloadTime = 5.5, emptyReloadTime = 6.0 },
	damage = { base = 18, head = 1.5, limb = 0.85, falloffStart = 45, falloffEnd = 120, minMultiplier = 0.7, maxRange = 420 },
	statusOnHit = { kind = "Spored", duration = 0.8 },
	spread = { hip = 4, ads = 0.9, perShot = 0.15, max = 6, recovery = 6, moving = 2.6 },
	recoil = { vertical = 0.6, horizontal = 0.55, adsMultiplier = 0.55, recovery = 9, kick = 0.05 },
	handling = { moveSpeed = 0.8, adsMoveSpeed = 0.45, adsTime = 0.4, equipTime = 0.9 },
	ads = { fov = 64 },
	visual = {
		body = Color3.fromRGB(95, 120, 60),
		accent = Color3.fromRGB(210, 190, 90),
		glow = Color3.fromRGB(220, 255, 120),
		style = "LMG",
	},
	audio = { fire = "LMGFire", reload = "Reload" },
}
