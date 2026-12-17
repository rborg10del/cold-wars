--!strict
--[[
	Loadouts (ModuleScript, ReplicatedStorage.Shared.Weapons.Loadouts)

	Default loadouts per faction, and the per-class presets the class menu offers. WeaponService validates every requested loadout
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

-- Class presets (brief section 5). Picked in the class menu (LoadoutMenuController); WeaponService validates.
Loadouts.Classes = {
	Immune = {
		Neutrophil = {
			Primary = "CytokineSMG",
			Secondary = "LysozymeMachinePistol",
			Grenade = "VitaminCGrenade",
			Ability = "HealingCapsule",
		},
		Macrophage = {
			Primary = "AntibodyShotgun",
			Secondary = "PerforinRevolver",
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
			Secondary = "LysozymeMachinePistol",
			Grenade = "VitaminCGrenade",
			Ability = "ImmuneBoost",
		},
		TCell = {
			Primary = "LeukocyteLance",
			Secondary = "LysozymeMachinePistol",
			Grenade = "VitaminCGrenade",
			Ability = "ImmuneBoost",
		},
		BCell = {
			Primary = "AntibioticLauncher",
			Secondary = "PerforinRevolver",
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
			Secondary = "PerforinRevolver",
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
		Corona = {
			Primary = "ViralSniper",
			Secondary = "PilusMachinePistol",
			Grenade = "ToxicGrenade",
			Ability = "Decoy",
		},
		Bacterium = {
			Primary = "BacterialShotgun",
			Secondary = "PrionHandCannon",
			Grenade = "ToxicGrenade",
			Ability = "Mutation",
		},
		Toxic = {
			Primary = "AcidLauncher",
			Secondary = "ToxinPistol",
			Grenade = "ToxicGrenade",
			Ability = "InfectiousTrap",
		},
		Swarm = {
			Primary = "FlagellumSMG",
			Secondary = "PilusMachinePistol",
			Grenade = "ToxicGrenade",
			Ability = "Decoy",
		},
		Spreader = {
			Primary = "ReplicationLauncher",
			Secondary = "PrionHandCannon",
			Grenade = "ToxicGrenade",
			Ability = "InfectiousTrap",
		},
		Armored = { Primary = "SporeMG", Secondary = "ToxinPistol", Grenade = "ToxicGrenade", Ability = "Mutation" },
		Mutant = {
			Primary = "MutationCannon",
			Secondary = "PrionHandCannon",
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

-- Combat role shown on each class card ("Assault", "Recon", ...). The class menu groups and
-- orders cards by RoleOrder so both factions line up role for role.
Loadouts.ClassRoles = {
	Rifleman = "Assault",
	Neutrophil = "Rusher",
	Macrophage = "Breacher",
	Lymphocyte = "Support",
	Dendritic = "Recon",
	TCell = "Sniper",
	BCell = "Demolition",
	Heavy = "Heavy",
	Influenza = "Assault",
	Swarm = "Rusher",
	Bacterium = "Breacher",
	Armored = "Support",
	Corona = "Recon",
	Toxic = "Specialist",
	Spreader = "Demolition",
	Mutant = "Heavy",
} :: { [string]: string }

Loadouts.RoleOrder =
	{ "Assault", "Rusher", "Breacher", "Support", "Recon", "Sniper", "Specialist", "Demolition", "Heavy" }

-- Classes of a faction sorted by role (then name), for menus.
function Loadouts.classesByRole(faction: string): { string }
	local rank: { [string]: number } = {}
	for i, role in Loadouts.RoleOrder do
		rank[role] = i
	end
	local list = {}
	for className in Loadouts.Classes[faction] or {} do
		table.insert(list, className)
	end
	table.sort(list, function(a, b)
		local ra = rank[Loadouts.ClassRoles[a] or ""] or 99
		local rb = rank[Loadouts.ClassRoles[b] or ""] or 99
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
	return list
end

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
