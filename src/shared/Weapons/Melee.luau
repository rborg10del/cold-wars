--!strict
--[[
	Melee (ModuleScript, ReplicatedStorage.Shared.Weapons.Melee)
	Quick melee per faction (weapons thread). Key T / gamepad R3 / touch "MELEE".
	Server: Combat/MeleeService validates the swing (cooldown, alive, cone, range, line
	of sight) and picks the target; the client only sends its aim direction.
	A hit from behind (victim facing away, BackstabDot) deals BackstabDamage.
	After a swing the attacker cannot fire for Lockout seconds (WeaponService checks).
]]

export type MeleeDef = {
	id: string,
	displayName: string,
	faction: string,
	damage: number,
	backstabDamage: number,
	range: number, -- studs from the attacker's eye to the victim's root (plus body slack)
	coneDegrees: number, -- half-angle around the aim direction
	cooldown: number,
	lockout: number,
	color: Color3,
	accent: Color3,
}

local Melee = {}

Melee.BackstabDot = 0.45 -- victim look · (victim - attacker) above this = from behind
Melee.BodySlack = 1.5 -- extra range for the victim's body radius

Melee.ByFaction = {
	Immune = {
		id = "Melee_Immune",
		displayName = "Membrane Bash",
		faction = "Immune",
		damage = 55,
		backstabDamage = 100,
		range = 5.5,
		coneDegrees = 50,
		cooldown = 0.9,
		lockout = 0.45,
		color = Color3.fromRGB(235, 245, 255),
		accent = Color3.fromRGB(120, 210, 255),
	},
	Pathogen = {
		id = "Melee_Pathogen",
		displayName = "Spike Lunge",
		faction = "Pathogen",
		damage = 55,
		backstabDamage = 100,
		range = 5.5,
		coneDegrees = 50,
		cooldown = 0.9,
		lockout = 0.45,
		color = Color3.fromRGB(170, 255, 70),
		accent = Color3.fromRGB(255, 80, 200),
	},
} :: { [string]: MeleeDef }

local byId: { [string]: MeleeDef } = {}
for _, def in Melee.ByFaction do
	byId[def.id] = def
end
Melee.ById = byId

function Melee.forFaction(faction: any): MeleeDef?
	return if type(faction) == "string" then Melee.ByFaction[faction] else nil
end

return Melee
