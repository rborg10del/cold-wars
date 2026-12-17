--!strict
--[[
	Loadouts (ModuleScript, ReplicatedStorage.Shared.Weapons.Loadouts)

	Default loadouts per faction, and the per-class presets the future class
	selection screen will use. WeaponService validates every requested loadout
	against WeaponRegistry (right faction, right slot) before applying it.
]]

export type Loadout = {
	Primary: string,
	Secondary: string,
	Grenade: string,
	Ability: string,
}

local Loadouts = {}

Loadouts.Default = {
	Immune = {
		Primary = "VaccineAR",
		Secondary = "InterferonPistol",
		Grenade = "VitaminCGrenade",
		Ability = "HealingCapsule",
	},
	Pathogen = { Primary = "InfectionAR", Secondary = "ToxinPistol", Grenade = "ToxicGrenade", Ability = "Mutation" },
} :: { [string]: Loadout }

-- Class presets (brief section 5). Class selection UI is a later task; WeaponService:SetLoadout accepts these.
Loadouts.Classes = {
	Immune = {
		Neutrophil = {
			Primary = "CytokineSMG",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "HealingCapsule",
		},
		Macrophage = {
			Primary = "AntibodyShotgun",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "AntibodyShield",
		},
		Lymphocyte = {
			Primary = "AntibodyMG",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "AntibodyShield",
		},
		Dendritic = {
			Primary = "ComplementDMR",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "ImmuneBoost",
		},
		TCell = {
			Primary = "LeukocyteLance",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "ImmuneBoost",
		},
		BCell = {
			Primary = "AntibioticLauncher",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "HealingCapsule",
		},
		Rifleman = {
			Primary = "VaccineAR",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "HealingCapsule",
		},
		Heavy = {
			Primary = "ImmuneResponseCannon",
			Secondary = "InterferonPistol",
			Grenade = "VitaminCGrenade",
			Ability = "AntibodyShield",
		},
	},
	Pathogen = {
		Influenza = {
			Primary = "InfectionAR",
			Secondary = "ToxinPistol",
			Grenade = "ToxicGrenade",
			Ability = "Mutation",
		},
		Corona = { Primary = "ViralSniper", Secondary = "ToxinPistol", Grenade = "ToxicGrenade", Ability = "Decoy" },
		Bacterium = {
			Primary = "BacterialShotgun",
			Secondary = "ToxinPistol",
			Grenade = "ToxicGrenade",
			Ability = "Mutation",
		},
		Toxic = {
			Primary = "AcidLauncher",
			Secondary = "ToxinPistol",
			Grenade = "ToxicGrenade",
			Ability = "InfectiousTrap",
		},
		Swarm = { Primary = "FlagellumSMG", Secondary = "ToxinPistol", Grenade = "ToxicGrenade", Ability = "Decoy" },
		Spreader = {
			Primary = "ReplicationLauncher",
			Secondary = "ToxinPistol",
			Grenade = "ToxicGrenade",
			Ability = "InfectiousTrap",
		},
		Armored = { Primary = "SporeMG", Secondary = "ToxinPistol", Grenade = "ToxicGrenade", Ability = "Mutation" },
		Mutant = {
			Primary = "MutationCannon",
			Secondary = "ToxinPistol",
			Grenade = "ToxicGrenade",
			Ability = "Mutation",
		},
	},
} :: { [string]: { [string]: Loadout } }

-- Class -> character attribute PathogenType (read by bonusVsTag, e.g. Antibiotic Launcher vs Bacteria).
Loadouts.ClassTags = {
	Bacterium = "Bacteria",
	Toxic = "Bacteria",
	Armored = "Bacteria",
} :: { [string]: string }

-- Short role blurbs for the class menu.
Loadouts.ClassBlurbs = {
	Rifleman = "Balanced rifle soldier.",
	Neutrophil = "First responder: fast SMG flanker.",
	Macrophage = "Engulfer: close-quarters shotgun tank.",
	Lymphocyte = "Suppression gunner with a shield.",
	TCell = "Killer T-cell marksman: tags targets for the team.",
	Dendritic = "Scout marksman: semi-auto DMR, extra damage to bacteria.",
	BCell = "Antibody factory: launcher support and healing.",
	Heavy = "Immune Response Cannon siege unit.",
	Influenza = "Fast-spreading rifle infector.",
	Corona = "Crowned sharpshooter with decoys.",
	Bacterium = "Rod-shaped brawler with a drum shotgun.",
	Toxic = "Acid and toxin area denial.",
	Swarm = "Flagellum-powered SMG rusher.",
	Spreader = "Replicating launcher for grouped targets.",
	Armored = "Spore gunner that hardens under fire.",
	Mutant = "Unstable Mutation Cannon heavy.",
} :: { [string]: string }

-- Number of grenades carried per life.
Loadouts.GrenadesPerLife = 2

return Loadouts
