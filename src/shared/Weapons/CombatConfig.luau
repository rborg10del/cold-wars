--!strict
--[[
	CombatConfig (ModuleScript, ReplicatedStorage.Shared.Weapons.CombatConfig)

	Global combat tunables shared by server validation and client prediction.
	Per-weapon numbers live in Shared/Weapons/Definitions/*. Change anti-cheat
	tolerances here, not inside the services.
]]

local CombatConfig = {
	MaxHealth = 100,

	-- Hit zones: multiplier is applied on top of a weapon's own head/limb multipliers.
	-- A part can override its zone with the attribute Hitzone = "Head" | "Body" | "Limb".
	HeadPartNames = { Head = true },
	LimbPartNames = {
		LeftArm = true,
		RightArm = true,
		LeftLeg = true,
		RightLeg = true,
		["Left Arm"] = true,
		["Right Arm"] = true,
		["Left Leg"] = true,
		["Right Leg"] = true,
		LeftUpperArm = true,
		LeftLowerArm = true,
		LeftHand = true,
		RightUpperArm = true,
		RightLowerArm = true,
		RightHand = true,
		LeftUpperLeg = true,
		LeftLowerLeg = true,
		LeftFoot = true,
		RightUpperLeg = true,
		RightLowerLeg = true,
		RightFoot = true,
	},

	-- Friendly fire. Self-damage from own explosives is scaled by each weapon's selfDamageMultiplier.
	FriendlyFire = false,

	-- ===== Server validation (anti-cheat) =====
	Validation = {
		-- Shot origin may be this far from the server's view of the shooter's head (studs).
		MaxOriginOffset = 7,
		-- Lag compensation window: how far back (seconds) the server will rewind targets.
		MaxRewind = 0.35,
		-- Extra slack (studs) when checking a claimed hit point against a rewound hitbox.
		HitboxTolerance = 2.5,
		-- Claimed hit point must lie within this many studs of the shot ray.
		RayTolerance = 2,
		-- Fire-rate check is a time budget: the average rate is exact, but a shot may arrive up to
		-- min(interval, JitterTolerance) seconds "early" to absorb network bunching.
		JitterTolerance = 0.15,
		-- Pellet direction may deviate this much (degrees) beyond the weapon's max spread.
		SpreadToleranceDeg = 2.5,
		-- Kick-off: a player exceeding this many rejected shots in 10 s is logged (not kicked automatically).
		SuspicionThreshold = 25,
		-- How often (seconds) target positions are sampled for rewind.
		HistoryInterval = 1 / 30,
		HistoryDuration = 1.0,
	},

	-- Generic per-remote rate limits (events per second, burst).
	RateLimits = {
		Fire = { rate = 40, burst = 20 },
		Reload = { rate = 4, burst = 4 },
		Equip = { rate = 8, burst = 6 },
		Throw = { rate = 3, burst = 3 },
		Ability = { rate = 4, burst = 4 },
		Aim = { rate = 12, burst = 8 },
	},

	-- Projectiles
	Projectiles = {
		MaxLifetime = 8,
		MaxActive = 250,
		-- Simulation step cap (seconds) to keep raycasts short.
		MaxStep = 1 / 30,
	},

	-- Explosions only damage through clear line of sight to some part of the target.
	ExplosionLosCheck = true,

	-- Kill credit: assists for anyone who dealt at least this much damage in the last AssistWindow seconds.
	AssistMinDamage = 25,
	AssistWindow = 10,

	-- Client feedback
	Feedback = {
		HitmarkerTime = 0.18,
		KillFeedSize = 5,
		KillFeedLife = 6,
		DamageIndicatorLife = 1.6,
		ShowRejectsInStudio = true, -- tiny top-left readout of server-rejected shots (tuning aid)
		DeathRecapTime = 8,
		-- Spectate-the-killer camera while dead (DeathCamController).
		DeathCam = { Enabled = true, Delay = 1.4, Distance = 9, Shoulder = 2.2, Height = 1.6 }, -- seconds the "eliminated by" panel stays (cleared on respawn)
		-- Accessibility outline (EnemyOutlineController; setting "EnemyOutline"). Yellow reads
		-- against both faction palettes for red/green colour blindness.
		EnemyOutline = { Range = 250, MaxOutlined = 16, Color = Color3.fromRGB(255, 214, 0) },
		CrosshairBase = 10, -- pixels of gap at zero spread
		CrosshairPerDegree = 9,
		FovDefault = 80,
	},

	-- Hit reactions (Combat/DamageService + client HitReactionController).
	-- Every hit broadcasts a flinch (throttled per victim); a single hit of at least
	-- StaggerDamage staggers the victim (Staggered status: short slow), then the victim is
	-- immune to stagger for StaggerImmunity seconds so nobody is stun-locked.
	HitReactions = {
		BroadcastInterval = 0.1, -- seconds between flinch broadcasts per victim
		StrengthPerDamage = 1 / 40, -- flinch strength per point of damage (1 = big hit)
		MaxStrength = 1.6,
		StaggerDamage = 45,
		StaggerDuration = 0.45,
		StaggerImmunity = 2.5,
		FlinchDistance = 180, -- studs; clients ignore flinches further away
		FlinchTime = 0.28, -- seconds for a flinch to settle
		FlinchAngle = 14, -- degrees of torso bend at strength 1
		HeadAngle = 10, -- extra neck snap on headshots
	},

	-- Movement-state modifiers applied by the client weapon controller (spread) and
	-- reported to the movement system (speed). Keys match MovementController:GetState().
	MovementSpread = {
		Stand = 1,
		Crouch = 0.75,
		Prone = 0.55,
		Slide = 1.4,
		Airborne = 2.0,
	},
	SprintToFireDelay = 0.18, -- seconds after sprint ends before you can fire

	-- Ammo stations (ResupplyService): parts tagged/attributed "AmmoResupply".
	Resupply = {
		Radius = 8,
		Cooldown = 15,
		-- Ammo globs dropped where a soldier (player or bot) dies.
		Drops = {
			Enabled = true,
			Lifetime = 20, -- seconds before a drop dissolves
			Max = 24, -- oldest drop is removed beyond this
			PickupRadius = 5,
			ReserveFraction = 0.35, -- of each weapon's max reserve
		},
	},

	-- Combat bots (BotService)
	Bots = {
		MeleeRange = 4.5, -- bots melee targets closer than this (Shared/Weapons/Melee)
		FillInStudio = 0, -- bots spawned on the enemy team when play-testing in Studio (0 = off; BotFillService now fills 15 v 15)
		TickRate = 15, -- decisions per second
		SightRange = 220,
		ReactionTime = 0.45, -- seconds from spotting to first shot
		AimErrorDeg = 1.6,
		AimErrorPerStud = 0.02,
		AimErrorPerSpeed = 0.08,
		HeadshotChance = 0.15,
		DamageMultiplier = 0.8, -- bots hit a bit softer than players
		BurstMin = 3,
		BurstMax = 7,
		BurstPause = 0.35,
		WalkSpeed = 16,
		RespawnTime = 6,
		CorpseTime = 4,
		GrenadeChance = 0.35, -- chance to throw when a throw check comes up
		GrenadeCooldown = 9, -- seconds between throw checks (randomised +-30%)
		GrenadeMinRange = 14,
		GrenadeMaxRange = 45,
		-- Class abilities and ultimates (AbilityService:UseForBot / UltimateService:UseForBot).
		AbilityFirstDelay = 8, -- seconds after spawn before the first ability (randomised 0.5x-1.5x)
		AbilityCooldownScale = 1.5, -- bots wait this times the ability's player cooldown
		AbilityHealBelow = 0.6, -- SelfHeal abilities only when below this health fraction
		UltimateDelay = 110, -- seconds alive before a bot may fire its ultimate (randomised 0.7x-1.3x)
		UltimateRange = 25, -- only with a target this close
		-- Difficulty tiers (multipliers on the values above). "Regular" is the default.
		-- Reaction/AimError < 1 = better; Damage/Health > 1 = tougher.
		Tiers = {
			Recruit = { Reaction = 1.5, AimError = 1.6, Headshot = 0.4, Damage = 0.75, Health = 0.8, Speed = 0.9 },
			Regular = { Reaction = 1, AimError = 1, Headshot = 1, Damage = 1, Health = 1, Speed = 1 },
			Veteran = { Reaction = 0.75, AimError = 0.7, Headshot = 1.5, Damage = 1.1, Health = 1.25, Speed = 1.05 },
			Elite = { Reaction = 0.55, AimError = 0.5, Headshot = 2, Damage = 1.2, Health = 2, Speed = 1.1 },
		} :: { [string]: { [string]: number } },
	},

	-- Test targets (TrainingDummyService). "Studio" = only when play-testing in Studio.
	TrainingDummies = {
		Enabled = "Studio" :: any,
		RespawnTime = 3,
	},
}

return CombatConfig
