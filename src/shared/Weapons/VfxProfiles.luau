--!strict
--[[
	VfxProfiles (ModuleScript, ReplicatedStorage.Shared.Weapons.VfxProfiles)
	Per-weapon cosmetic style, read by client CombatFx. Colors come from each weapon's
	visual palette; this file only picks the *shape* of each effect so every weapon has
	its own look without any texture/asset ids.

	muzzle:    Squirt (liquid spray) | Burst (big flash) | Spores (drifting puffs) | Plasma (ring) | Glob (wet blob) | Spark
	tracer:    Line | Droplets (string of beads) | Beam (thick, slow fade) | Wobble (wavy spore stream) | None
	impact:    Splash | Spark | Spore | Ooze | Antibody (Y-shaped shards)
	explosion: Citrus | Toxic | Plasma | Mutation | Antibiotic | Acid | Replicate
]]

export type Profile = {
	muzzle: string,
	tracer: string,
	impact: string,
	explosion: string?,
	tracerEvery: number?, -- draw a tracer every Nth round (1 = every round)
}

local DEFAULT: Profile = { muzzle = "Spark", tracer = "Line", impact = "Spark" }

local VfxProfiles: { [string]: Profile } = {
	-- Immune
	VaccineAR = { muzzle = "Squirt", tracer = "Droplets", impact = "Splash", tracerEvery = 1 },
	CytokineSMG = { muzzle = "Spark", tracer = "Line", impact = "Spark", tracerEvery = 2 },
	AntibodyShotgun = { muzzle = "Burst", tracer = "Line", impact = "Antibody" },
	LeukocyteLance = { muzzle = "Plasma", tracer = "Beam", impact = "Splash" },
	ComplementDMR = { muzzle = "Burst", tracer = "Line", impact = "Antibody" },
	InterleukinBurstRifle = { muzzle = "Squirt", tracer = "Droplets", impact = "Splash", tracerEvery = 1 },
	OpsoninCarbine = { muzzle = "Burst", tracer = "Line", impact = "Antibody" },
	AntibodyMG = { muzzle = "Spark", tracer = "Line", impact = "Antibody", tracerEvery = 2 },
	AntibioticLauncher = { muzzle = "Burst", tracer = "None", impact = "Splash", explosion = "Antibiotic" },
	ImmuneResponseCannon = { muzzle = "Plasma", tracer = "None", impact = "Spark", explosion = "Plasma" },
	InterferonPistol = { muzzle = "Squirt", tracer = "Droplets", impact = "Splash" },
	LysozymeMachinePistol = { muzzle = "Spark", tracer = "Line", impact = "Spark", tracerEvery = 2 },
	PerforinRevolver = { muzzle = "Burst", tracer = "Line", impact = "Antibody" },
	VitaminCGrenade = { muzzle = "Spark", tracer = "None", impact = "Splash", explosion = "Citrus" },
	-- Pathogen
	InfectionAR = { muzzle = "Glob", tracer = "Droplets", impact = "Ooze", tracerEvery = 1 },
	FlagellumSMG = { muzzle = "Spark", tracer = "Wobble", impact = "Ooze", tracerEvery = 2 },
	BacterialShotgun = { muzzle = "Burst", tracer = "Droplets", impact = "Ooze" },
	ViralSniper = { muzzle = "Plasma", tracer = "Beam", impact = "Ooze" },
	CapsidDMR = { muzzle = "Burst", tracer = "Wobble", impact = "Ooze" },
	PlasmidBurstRifle = { muzzle = "Glob", tracer = "Droplets", impact = "Ooze", tracerEvery = 1 },
	SporeMG = { muzzle = "Spores", tracer = "Wobble", impact = "Spore", tracerEvery = 2 },
	ReplicationLauncher = { muzzle = "Glob", tracer = "None", impact = "Ooze", explosion = "Replicate" },
	AcidLauncher = { muzzle = "Glob", tracer = "None", impact = "Ooze", explosion = "Acid" },
	MutationCannon = { muzzle = "Plasma", tracer = "None", impact = "Ooze", explosion = "Mutation" },
	ToxinPistol = { muzzle = "Glob", tracer = "Droplets", impact = "Ooze" },
	PilusMachinePistol = { muzzle = "Spark", tracer = "Wobble", impact = "Ooze", tracerEvery = 2 },
	PrionHandCannon = { muzzle = "Plasma", tracer = "Droplets", impact = "Ooze" },
	ToxicGrenade = { muzzle = "Spark", tracer = "None", impact = "Ooze", explosion = "Toxic" },
}

return (
	setmetatable(VfxProfiles :: any, {
		__index = function()
			return DEFAULT
		end,
	}) :: any
) :: { [string]: Profile }
