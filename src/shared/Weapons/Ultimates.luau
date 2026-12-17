--!strict
--[[
	Ultimates (ModuleScript, ReplicatedStorage.Shared.Weapons.Ultimates)
	One ultimate per faction, charged by fighting (a killstreak-style meter that does not
	reset on death). Server: Combat/UltimateService. Charge is replicated as the player
	attribute "UltCharge" (0..100). Key X / gamepad D-pad down / touch "ULT".

	Charge sources (Ultimates.Charge): damage dealt, kills, assists, objective time, passive.

	Immune  — Cytokine Storm: a signalling pulse from the user. Enemies in range and in
	          line of sight are tagged (Opsonized) for everyone; allies in range are healed
	          and get Boosted (take less damage). Team play ultimate.
	Pathogen — Outbreak: the user ruptures in a viral burst (no self damage): heavy blast
	          damage around them and a lingering infectious cloud that blocks vision.
]]

export type UltimateDef = {
	id: string,
	displayName: string,
	faction: string,
	description: string,
	radius: number,
	-- Cytokine Storm
	healAllies: number?,
	allyStatus: { kind: string, duration: number }?,
	enemyStatus: { kind: string, duration: number }?,
	-- Outbreak
	explosion: { radius: number, damage: number, minDamage: number }?,
	zone: { kind: string, radius: number, duration: number, dps: number, blocksVision: boolean?, status: any? }?,
	color: Color3,
	accent: Color3,
}

local Ultimates = {}

Ultimates.Charge = {
	Max = 100,
	PerDamage = 0.12, -- per point of damage dealt to enemies (100 dmg = 12)
	PerKill = 18,
	PerAssist = 8,
	PerSecond = 0.35, -- passive, while alive
	KeepOnDeath = true,
}

Ultimates.ByFaction = {
	Immune = {
		id = "CytokineStorm",
		displayName = "Cytokine Storm",
		faction = "Immune",
		description = "Tags every enemy in sight within 45 studs for 8 s; heals allies within 30 studs for 60 and boosts them.",
		radius = 45,
		healAllies = 60,
		allyStatus = { kind = "Boosted", duration = 8 },
		enemyStatus = { kind = "Opsonized", duration = 8 },
		color = Color3.fromRGB(150, 220, 255),
		accent = Color3.fromRGB(255, 255, 255),
	},
	Pathogen = {
		id = "Outbreak",
		displayName = "Outbreak",
		faction = "Pathogen",
		description = "Viral burst: up to 120 damage within 16 studs, then a 7 s infectious cloud that blocks vision.",
		radius = 16,
		explosion = { radius = 16, damage = 120, minDamage = 30 },
		zone = {
			kind = "ToxicCloud",
			radius = 14,
			duration = 7,
			dps = 10,
			blocksVision = true,
			status = { kind = "Infected", duration = 3, stacks = 1 },
		},
		color = Color3.fromRGB(170, 255, 80),
		accent = Color3.fromRGB(230, 70, 200),
	},
} :: { [string]: UltimateDef }

function Ultimates.forFaction(faction: string?): UltimateDef?
	return if faction then Ultimates.ByFaction[faction] else nil
end

return Ultimates
