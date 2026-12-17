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

-- Class presets: 8 per faction, one per role (Loadouts.Roles). The class names are the
-- biology flavour and key the class bodies (Server/Characters) and unlock levels.
-- `Primary` is the default primary; PrimaryOptions lists the alternatives a class may pick.
local function kit(primary: string, secondary: string, grenade: string, ability: string): Loadout
	return { Primary = primary, Secondary = secondary, Grenade = grenade, Ability = ability }
end

Loadouts.Classes = {
	Immune = {
		Rifleman = kit("VaccineAR", "InterferonPistol", "VitaminCGrenade", "HealingCapsule"),
		Neutrophil = kit("CytokineSMG", "LysozymeMachinePistol", "VitaminCGrenade", "HealingCapsule"),
		Macrophage = kit("AntibodyShotgun", "PerforinRevolver", "VitaminCGrenade", "ImmuneBoost"),
		Dendritic = kit("InterleukinBurstRifle", "InterferonPistol", "VitaminCGrenade", "HealingPulse"),
		TCell = kit("LeukocyteLance", "LysozymeMachinePistol", "VitaminCGrenade", "ImmuneBoost"),
		Lymphocyte = kit("OpsoninCarbine", "InterferonPistol", "VitaminCGrenade", "AntibodyShield"),
		BCell = kit("AntibioticLauncher", "PerforinRevolver", "VitaminCGrenade", "HealingCapsule"),
		Heavy = kit("ImmuneResponseCannon", "PerforinRevolver", "VitaminCGrenade", "AntibodyShield"),
	},
	Pathogen = {
		Influenza = kit("InfectionAR", "ToxinPistol", "ToxicGrenade", "Mutation"),
		Swarm = kit("FlagellumSMG", "PilusMachinePistol", "ToxicGrenade", "Decoy"),
		Bacterium = kit("BacterialShotgun", "PrionHandCannon", "ToxicGrenade", "Mutation"),
		Spreader = kit("PlasmidBurstRifle", "ToxinPistol", "ToxicGrenade", "SymbioticBloom"),
		Corona = kit("ViralSniper", "PilusMachinePistol", "ToxicGrenade", "Decoy"),
		Armored = kit("ReplicationLauncher", "ToxinPistol", "ToxicGrenade", "BiofilmWall"),
		Toxic = kit("AcidLauncher", "PrionHandCannon", "ToxicGrenade", "InfectiousTrap"),
		Mutant = kit("MutationCannon", "PrionHandCannon", "ToxicGrenade", "Mutation"),
	},
} :: { [string]: { [string]: Loadout } }

-- Primary choices per class (first = default, must equal Classes[..].Primary). Tank picks
-- shotgun or machine gun; Recon/Sniper picks the one-shot sniper or the marksman rifle.
Loadouts.PrimaryOptions = {
	Macrophage = { "AntibodyShotgun", "AntibodyMG" },
	TCell = { "LeukocyteLance", "ComplementDMR" },
	Bacterium = { "BacterialShotgun", "SporeMG" },
	Corona = { "ViralSniper", "CapsidDMR" },
} :: { [string]: { string } }

-- Short labels for the primary choice buttons in the class menu.
Loadouts.OptionLabels = {
	AntibodyShotgun = "SHOTGUN",
	AntibodyMG = "LMG",
	LeukocyteLance = "SNIPER",
	ComplementDMR = "MARKSMAN",
	BacterialShotgun = "SHOTGUN",
	SporeMG = "LMG",
	ViralSniper = "SNIPER",
	CapsidDMR = "MARKSMAN",
} :: { [string]: string }

-- Primaries a class may use (its options, or just its default).
function Loadouts.primaryOptions(faction: string, className: string): { string }
	local options = Loadouts.PrimaryOptions[className]
	if options then
		return options
	end
	local loadout = (Loadouts.Classes[faction] or {})[className]
	return if loadout then { loadout.Primary } else {}
end

-- The class loadout with `primary` swapped in, or nil if that primary is not an option.
function Loadouts.withPrimary(faction: string, className: string, primary: string?): Loadout?
	local loadout = (Loadouts.Classes[faction] or {})[className]
	if not loadout then
		return nil
	end
	if primary == nil or primary == loadout.Primary then
		return loadout
	end
	if not table.find(Loadouts.primaryOptions(faction, className), primary) then
		return nil
	end
	return kit(primary, loadout.Secondary, loadout.Grenade, loadout.Ability)
end

-- Class -> character attribute PathogenType (read by bonusVsTag, e.g. Antibiotic Launcher vs Bacteria).
Loadouts.ClassTags = {
	Bacterium = "Bacteria",
	Toxic = "Bacteria",
	Armored = "Bacteria",
} :: { [string]: string }

-- Roles (Risto's list, Recon and Sniper merged, plus Specialist and Demolition to make 8).
-- The class menu shows one card per role in this order; ClassRoles maps class -> role id.
Loadouts.Roles = {
	{ Id = "Assault", Title = "ASSAULT / OFFENSE", Blurb = "Front-line rifle. Pushes objectives." },
	{ Id = "Tank", Title = "TANK / HEAVY", Blurb = "Soaks damage. Shotgun or machine gun." },
	{ Id = "Medic", Title = "SUPPORT / MEDIC", Blurb = "Burst rifle and a team heal pulse." },
	{ Id = "Recon", Title = "RECON / SNIPER", Blurb = "Long range. Sniper or marksman rifle." },
	{ Id = "Engineer", Title = "ENGINEER / DEFENSE", Blurb = "Deploys walls and holds a line." },
	{ Id = "Flanker", Title = "FLANKER / INFILTRATOR", Blurb = "Fast SMG. Hits from the side." },
	{ Id = "Specialist", Title = "SPECIALIST / AREA DENIAL", Blurb = "Launcher that leaves lingering zones." },
	{ Id = "Demolition", Title = "DEMOLITION / SIEGE", Blurb = "Charged cannon. Breaks cores and groups." },
}

Loadouts.ClassRoles = {
	Rifleman = "Assault",
	Macrophage = "Tank",
	Dendritic = "Medic",
	TCell = "Recon",
	Lymphocyte = "Engineer",
	Neutrophil = "Flanker",
	BCell = "Specialist",
	Heavy = "Demolition",
	Influenza = "Assault",
	Bacterium = "Tank",
	Spreader = "Medic",
	Corona = "Recon",
	Armored = "Engineer",
	Swarm = "Flanker",
	Toxic = "Specialist",
	Mutant = "Demolition",
} :: { [string]: string }

Loadouts.RoleOrder = {} :: { string }
Loadouts.RoleTitles = {} :: { [string]: string }
for _, role in Loadouts.Roles do
	table.insert(Loadouts.RoleOrder, role.Id)
	Loadouts.RoleTitles[role.Id] = role.Title
end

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
	Macrophage = "Engulfer: soaks fire, shotgun or machine gun.",
	Dendritic = "Field medic: burst rifle, heals nearby allies.",
	TCell = "Killer T-cell: Lance tags targets, or the DMR for follow-ups.",
	Lymphocyte = "Builds Antibody Shields and holds them with a fast carbine.",
	Neutrophil = "First responder: fast SMG flanker.",
	BCell = "Antibody factory: antibiotic haze denies ground.",
	Heavy = "Immune Response Cannon siege unit.",
	Influenza = "Fast-spreading rifle infector.",
	Bacterium = "Hardened brawler: drum shotgun or spore machine gun.",
	Spreader = "Field medic: burst rifle, regrows nearby allies.",
	Corona = "Crowned sharpshooter: sniper or capsid DMR, with decoys.",
	Armored = "Grows biofilm walls and shells defenders with bomblets.",
	Swarm = "Flagellum-powered SMG rusher.",
	Toxic = "Acid pools and spore traps deny ground.",
	Mutant = "Unstable Mutation Cannon siege unit.",
} :: { [string]: string }

-- Number of grenades carried per life.
Loadouts.GrenadesPerLife = 2

return Loadouts
