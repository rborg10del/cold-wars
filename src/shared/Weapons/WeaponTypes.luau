--!strict
--[[
	WeaponTypes (ModuleScript, ReplicatedStorage.Shared.Weapons.WeaponTypes)

	Type definitions for weapon data. Every file under Shared/Weapons/Definitions
	returns a WeaponDef. WeaponRegistry fills defaults and validates on load, so a
	typo in a definition fails loudly at startup instead of mid-match.

	Units: damage in HP (players have 100), distances in studs, times in seconds,
	angles in degrees, rpm = rounds per minute.
]]

export type Faction = "Immune" | "Pathogen"
export type Slot = "Primary" | "Secondary" | "Grenade"
export type Category = "AR" | "SMG" | "Shotgun" | "Sniper" | "LMG" | "Pistol" | "Launcher" | "Cannon" | "Grenade"
export type Kind = "Hitscan" | "Projectile" | "Throwable"
export type FireMode = "Auto" | "Semi" | "Burst" | "Charge"

export type StatusOnHit = {
	kind: string, -- key in Shared/Weapons/StatusEffects
	duration: number,
	stacks: number?, -- stacks added per hit (default 1)
}

export type ZoneSpec = {
	kind: string, -- key in StatusEffects-style zone table, e.g. "ToxicCloud"
	radius: number,
	duration: number,
	dps: number, -- damage per second to enemies inside
	status: StatusOnHit?, -- applied every tick to enemies inside
	healAllies: number?, -- heal per second to the owner's team inside
	blocksVision: boolean?,
}

export type ExplosionSpec = {
	radius: number,
	damage: number, -- at the center
	minDamage: number, -- at the edge
	selfDamageMultiplier: number?,
	status: StatusOnHit?,
}

export type SplitSpec = {
	count: number,
	spreadDeg: number,
	speedMultiplier: number,
	fuse: number,
	explosion: ExplosionSpec,
}

export type ProjectileSpec = {
	speed: number,
	gravityScale: number, -- 1 = full workspace gravity
	radius: number, -- collision radius
	lifetime: number?,
	directDamage: number?, -- extra damage on a direct body hit
	fuse: number?, -- explode after this many seconds even without impact
	bounces: number?, -- number of bounces before exploding on impact (throwables)
	bounceDamping: number?,
	explodeOnImpact: boolean?,
	explosion: ExplosionSpec?,
	split: SplitSpec?,
	zone: ZoneSpec?,
	unstable: number?, -- random +/- fraction applied to explosion damage (server-rolled)
}

export type WeaponDef = {
	id: string,
	displayName: string,
	faction: Faction,
	slot: Slot,
	category: Category,
	kind: Kind,
	role: string,
	description: string,
	counterplay: string,

	fire: {
		mode: FireMode,
		rpm: number,
		burstCount: number?,
		burstRpm: number?,
		chargeTime: number?, -- Charge mode: hold time for a full shot
		minCharge: number?, -- Charge mode: fraction of chargeTime needed to fire at all
	},

	ammo: {
		magazine: number,
		reserve: number,
		reloadTime: number,
		emptyReloadTime: number?,
		shellReload: number?, -- if set, reload one round every N seconds (interruptible)
	},

	damage: {
		base: number,
		head: number, -- multiplier
		limb: number, -- multiplier
		pellets: number,
		falloffStart: number,
		falloffEnd: number,
		minMultiplier: number,
		maxRange: number,
	},

	projectile: ProjectileSpec?,
	statusOnHit: StatusOnHit?,
	bonusVsTag: { tag: string, multiplier: number }?, -- e.g. Antibiotic Launcher vs Bacteria

	spread: {
		hip: number,
		ads: number,
		perShot: number,
		max: number,
		recovery: number, -- degrees per second
		moving: number, -- extra degrees while moving at full speed
	},

	recoil: {
		vertical: number, -- camera degrees per shot
		horizontal: number, -- random +/- degrees per shot
		adsMultiplier: number,
		recovery: number, -- spring speed returning the camera
		kick: number, -- viewmodel kick back (studs)
	},

	handling: {
		moveSpeed: number, -- multiplier on walk speed while equipped
		adsMoveSpeed: number, -- multiplier while aiming
		adsTime: number,
		equipTime: number,
		sprintOutTime: number?, -- override of CombatConfig.SprintToFireDelay
	},

	ads: {
		fov: number,
		scoped: boolean?,
		sway: number?, -- scope sway amplitude (degrees)
	},

	visual: {
		body: Color3,
		accent: Color3,
		glow: Color3,
		tracer: boolean?,
		tracerWidth: number?,
		style: string?, -- ModelBuilder archetype override
	},

	audio: { [string]: string }?, -- logical sound names -> SoundLibrary keys
}

return {}
