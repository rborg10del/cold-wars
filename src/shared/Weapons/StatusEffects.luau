--!strict
--[[
	StatusEffects (ModuleScript, ReplicatedStorage.Shared.Weapons.StatusEffects)

	Data for status effects applied by weapons, zones and abilities. The server
	(Combat/StatusService) applies them; clients read the replicated character
	attributes for HUD/vfx.

	Fields:
		dps            damage per second per stack
		maxStacks      cap on stacks (stacks refresh duration)
		speedMultiplier movement multiplier while active (published to character attribute StatusSpeedMultiplier)
		revealed       target is outlined for the opposing team (attribute "Revealed")
		color          HUD / vfx tint
]]

export type StatusDef = {
	dps: number?,
	maxStacks: number?,
	speedMultiplier: number?,
	revealed: boolean?,
	damageTakenMultiplier: number?,
	color: Color3,
	label: string,
}

local StatusEffects: { [string]: StatusDef } = {
	Infected = { dps = 4, maxStacks = 3, color = Color3.fromRGB(150, 255, 60), label = "INFECTED" },
	ViralLoad = { dps = 6, maxStacks = 1, color = Color3.fromRGB(230, 80, 255), label = "VIRAL LOAD" },
	Spored = { speedMultiplier = 0.85, color = Color3.fromRGB(220, 255, 120), label = "SPORED" },
	Corroded = { speedMultiplier = 0.8, color = Color3.fromRGB(160, 255, 40), label = "CORRODED" },
	Opsonized = { revealed = true, color = Color3.fromRGB(120, 220, 255), label = "TAGGED" },
	-- Ability-driven
	Mutated = {
		damageTakenMultiplier = 0.7,
		speedMultiplier = 0.9,
		color = Color3.fromRGB(255, 80, 200),
		label = "MUTATED",
	},
	-- Hit reaction (DamageService): brief slow after a single big hit
	Staggered = { speedMultiplier = 0.55, color = Color3.fromRGB(255, 170, 90), label = "STAGGERED" },
	Boosted = { damageTakenMultiplier = 0.8, color = Color3.fromRGB(255, 220, 90), label = "BOOSTED" },
}

return StatusEffects
