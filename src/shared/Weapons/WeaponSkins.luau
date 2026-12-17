--!strict
--[[
	WeaponSkins (ModuleScript, ReplicatedStorage.Shared.Weapons.WeaponSkins)
	Cosmetic weapon finishes. A skin only recolours the part-built weapon model
	(body / accent / glow, optional body material). It never changes stats, and
	tracers/impacts keep the weapon's own colours so fights stay readable.

	Unlocks:
	  * Faction finishes unlock by player level (any weapon of that faction).
	  * Mastery finishes unlock per weapon by kills with that weapon.

	Data flow: ArmoryService (server) validates requests, saves the choice in the
	player profile and publishes it as the player attribute `Skin_<weaponId>`.
	Kills per weapon are published as `WKills_<weaponId>`.

	API:
		WeaponSkins.list(faction) -> { Skin }           -- in display order, "Standard" first
		WeaponSkins.get(id) -> Skin?
		WeaponSkins.isUnlocked(skin, level, weaponKills) -> boolean
		WeaponSkins.isUnlockedFor(player, weaponId, skin) -> boolean  -- reads Level / WKills_ attributes
		WeaponSkins.requirement(skin) -> string           -- "Level 14" / "50 kills"
		WeaponSkins.visual(def, skinId?) -> Visual        -- def.visual with the skin applied
		WeaponSkins.attribute(weaponId) / killsAttribute(weaponId) -> string
]]

local RunService = game:GetService("RunService")

local WeaponTypes = require(script.Parent.WeaponTypes)
local Unlocks = require(script.Parent.Unlocks)

type WeaponDef = WeaponTypes.WeaponDef

export type Skin = {
	Id: string,
	Name: string,
	Faction: string?, -- nil = any faction
	Level: number?, -- player level needed
	Kills: number?, -- kills with this weapon needed (mastery)
	Body: Color3?,
	Accent: Color3?,
	Glow: Color3?,
	Material: Enum.Material?, -- applied to body-coloured parts
}

local WeaponSkins = {}

WeaponSkins.DefaultId = "Standard"

local SKINS: { Skin } = {
	{ Id = "Standard", Name = "Standard" },

	-- Immune System finishes (by level)
	{
		Id = "PlasmaGold",
		Name = "Plasma Gold",
		Faction = "Immune",
		Level = 6,
		Body = Color3.fromRGB(250, 236, 200),
		Accent = Color3.fromRGB(230, 170, 40),
		Glow = Color3.fromRGB(255, 220, 120),
	},
	{
		Id = "Cryo",
		Name = "Cryo",
		Faction = "Immune",
		Level = 14,
		Body = Color3.fromRGB(200, 236, 250),
		Accent = Color3.fromRGB(110, 200, 240),
		Glow = Color3.fromRGB(190, 250, 255),
		Material = Enum.Material.Glass,
	},
	{
		Id = "LymphJade",
		Name = "Lymph Jade",
		Faction = "Immune",
		Level = 24,
		Body = Color3.fromRGB(214, 244, 226),
		Accent = Color3.fromRGB(40, 170, 120),
		Glow = Color3.fromRGB(120, 255, 190),
	},
	{
		Id = "AntigenChrome",
		Name = "Antigen Chrome",
		Faction = "Immune",
		Level = 40,
		Body = Color3.fromRGB(190, 196, 210),
		Accent = Color3.fromRGB(70, 90, 255),
		Glow = Color3.fromRGB(150, 170, 255),
		Material = Enum.Material.Metal,
	},

	-- Pathogen finishes (by level)
	{
		Id = "Necrotic",
		Name = "Necrotic",
		Faction = "Pathogen",
		Level = 6,
		Body = Color3.fromRGB(70, 80, 60),
		Accent = Color3.fromRGB(120, 40, 50),
		Glow = Color3.fromRGB(200, 255, 90),
	},
	{
		Id = "Biolume",
		Name = "Biolume",
		Faction = "Pathogen",
		Level = 14,
		Body = Color3.fromRGB(24, 28, 40),
		Accent = Color3.fromRGB(30, 120, 160),
		Glow = Color3.fromRGB(80, 255, 240),
	},
	{
		Id = "PrionViolet",
		Name = "Prion Violet",
		Faction = "Pathogen",
		Level = 24,
		Body = Color3.fromRGB(90, 40, 120),
		Accent = Color3.fromRGB(200, 80, 255),
		Glow = Color3.fromRGB(230, 160, 255),
	},
	{
		Id = "RustPlague",
		Name = "Rust Plague",
		Faction = "Pathogen",
		Level = 40,
		Body = Color3.fromRGB(130, 70, 40),
		Accent = Color3.fromRGB(60, 40, 30),
		Glow = Color3.fromRGB(255, 140, 50),
		Material = Enum.Material.CorrodedMetal,
	},

	-- Mastery finishes (any faction, per weapon)
	{
		Id = "Veteran",
		Name = "Veteran",
		Kills = 50,
		Body = Color3.fromRGB(40, 42, 48),
		Accent = Color3.fromRGB(150, 150, 160),
	},
	{
		Id = "Apex",
		Name = "Apex",
		Kills = 200,
		Body = Color3.fromRGB(20, 20, 22),
		Accent = Color3.fromRGB(255, 200, 60),
		Glow = Color3.fromRGB(255, 240, 180),
		Material = Enum.Material.Metal,
	},
}

local byId: { [string]: Skin } = {}
for _, skin in SKINS do
	byId[skin.Id] = table.freeze(skin)
end
table.freeze(SKINS)

function WeaponSkins.get(id: string?): Skin?
	return if id then byId[id] else nil
end

function WeaponSkins.list(faction: string): { Skin }
	local out = {}
	for _, skin in SKINS do
		if skin.Faction == nil or skin.Faction == faction then
			table.insert(out, skin)
		end
	end
	return out
end

function WeaponSkins.isUnlocked(skin: Skin, level: number, weaponKills: number): boolean
	if skin.Level and level < skin.Level then
		return false
	end
	if skin.Kills and weaponKills < skin.Kills then
		return false
	end
	return true
end

function WeaponSkins.isUnlockedFor(player: Player, weaponId: string, skin: Skin): boolean
	if Unlocks.UnlockAllInStudio and RunService:IsStudio() then
		return true
	end
	local level = player:GetAttribute("Level")
	local kills = player:GetAttribute(`WKills_{weaponId}`)
	return WeaponSkins.isUnlocked(
		skin,
		if type(level) == "number" then level else 1,
		if type(kills) == "number" then kills else 0
	)
end

function WeaponSkins.requirement(skin: Skin): string
	if skin.Kills then
		return `{skin.Kills} kills`
	elseif skin.Level then
		return `Level {skin.Level}`
	end
	return "Unlocked"
end

function WeaponSkins.attribute(weaponId: string): string
	return `Skin_{weaponId}`
end

function WeaponSkins.killsAttribute(weaponId: string): string
	return `WKills_{weaponId}`
end

-- Applies the skin to the weapon's visual table (returns a fresh table; def stays frozen).
function WeaponSkins.visual(def: WeaponDef, skinId: string?): any
	local v = table.clone(def.visual :: any)
	local skin = WeaponSkins.get(skinId)
	if not skin or (skin.Faction and skin.Faction ~= def.faction) then
		return v
	end
	v.body = skin.Body or v.body
	v.accent = skin.Accent or v.accent
	v.glow = skin.Glow or v.glow
	v.bodyMaterial = skin.Material
	v.skinId = skin.Id
	return v
end

return table.freeze(WeaponSkins)
