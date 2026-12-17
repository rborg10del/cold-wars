--!strict
--[[
	Abilities (ModuleScript, ReplicatedStorage.Shared.Weapons.Abilities)

	Ability data. Server: Combat/AbilityService validates cooldowns and runs the
	effect. Client: WeaponController sends the request on the ability key (E) and
	CombatHudController draws the cooldown.

	kind:
		SelfHeal   heal over time + cleanse negative statuses
		Barrier    deploy a destructible wall in front of the player
		SelfStatus apply a status to yourself (Mutated, Boosted)
		Trap       place a proximity trap that spawns a zone + status on trigger
		Decoy      spawn a fake running copy of yourself that draws fire
]]

export type AbilityDef = {
	id: string,
	displayName: string,
	faction: string,
	kind: string,
	cooldown: number,
	description: string,
	counterplay: string,
	-- kind-specific
	heal: number?,
	duration: number?,
	status: string?,
	health: number?,
	size: Vector3?,
	radius: number?,
	maxActive: number?,
	zone: any?,
	color: Color3,
}

local Abilities: { [string]: AbilityDef } = {
	HealingCapsule = {
		id = "HealingCapsule",
		displayName = "Healing Capsule",
		faction = "Immune",
		kind = "SelfHeal",
		cooldown = 20,
		heal = 50,
		duration = 3,
		description = "Inject a capsule: heal 50 HP over 3 s and cleanse infection, viral load, spores and acid.",
		counterplay = "Healing is gradual — burst the target before it lands.",
		color = Color3.fromRGB(120, 255, 170),
	},
	AntibodyShield = {
		id = "AntibodyShield",
		displayName = "Antibody Shield",
		faction = "Immune",
		kind = "Barrier",
		cooldown = 25,
		health = 350,
		duration = 12,
		size = Vector3.new(9, 7, 1),
		maxActive = 1,
		description = "Deploy a translucent antibody wall (350 HP, 12 s) that blocks bullets and projectiles.",
		counterplay = "Shoot it down, flank around it, or wait it out.",
		color = Color3.fromRGB(120, 200, 255),
	},
	ImmuneBoost = {
		id = "ImmuneBoost",
		displayName = "Immune Boost",
		faction = "Immune",
		kind = "SelfStatus",
		cooldown = 28,
		status = "Boosted",
		duration = 6,
		description = "Take 20% less damage for 6 s.",
		counterplay = "Disengage until it ends; the gold glow is visible to enemies.",
		color = Color3.fromRGB(255, 220, 90),
	},
	Mutation = {
		id = "Mutation",
		displayName = "Mutation",
		faction = "Pathogen",
		kind = "SelfStatus",
		cooldown = 25,
		status = "Mutated",
		duration = 6,
		description = "Harden your capsid: take 30% less damage for 6 s but move 10% slower.",
		counterplay = "Slower target — reposition or use explosives' splash on cover.",
		color = Color3.fromRGB(255, 80, 200),
	},
	InfectiousTrap = {
		id = "InfectiousTrap",
		displayName = "Infectious Trap",
		faction = "Pathogen",
		kind = "Trap",
		cooldown = 18,
		radius = 6,
		duration = 60,
		maxActive = 2,
		zone = {
			kind = "ToxicCloud",
			radius = 10,
			duration = 5,
			dps = 10,
			status = { kind = "Opsonized", duration = 4 },
		},
		description = "Place a pulsing spore pod. When an enemy comes within 6 studs it bursts into a toxic cloud and reveals them.",
		counterplay = "Pods glow faintly and can be shot (30 HP).",
		color = Color3.fromRGB(170, 255, 80),
	},
	Decoy = {
		id = "Decoy",
		displayName = "Replication Decoy",
		faction = "Pathogen",
		kind = "Decoy",
		cooldown = 18,
		duration = 6,
		health = 40,
		description = "Bud off a copy of yourself that runs forward for 6 s, drawing fire.",
		counterplay = "Decoys don't shoot and pop in one or two hits.",
		color = Color3.fromRGB(230, 80, 255),
	},
}

return Abilities
