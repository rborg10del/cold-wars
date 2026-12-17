--!strict
--[[
	Remotes (ModuleScript, ReplicatedStorage.Shared.Net.Remotes)

	Single place that owns every RemoteEvent / RemoteFunction / UnreliableRemoteEvent.
	The server creates them on first use inside ReplicatedStorage.Remotes; clients wait
	for them. Never create remotes anywhere else.

	Usage:
		local Remotes = require(ReplicatedStorage.Shared.Net.Remotes)
		local ev = Remotes.event(Remotes.Names.StanceChanged)
		local un = Remotes.unreliable(Remotes.Names.LookUpdate)
		local fn = Remotes.func(Remotes.Names.RequestTeam)

	Add new names to `Names` below so every system shares one list.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"

local Remotes = {}

Remotes.Names = {
	-- Movement
	StanceChanged = "StanceChanged", -- client -> server: (stance: string); server -> client: corrected stance
	LookUpdate = "LookUpdate", -- unreliable client -> server: (pitch: number radians, lean: number -1..1)
	-- Teams / match
	RequestTeam = "RequestTeam", -- RemoteFunction client -> server: (team: string?) -> (ok, team)
	RequestStrain = "RequestStrain", -- RemoteFunction C->S: (team, strainId) -> (ok, message); cosmetic, level-gated
	DebugCommand = "DebugCommand", -- C->S: (command, arg?); Studio or place owner only (DebugService)
	VoteMap = "VoteMap", -- C->S: stageId; lobby only, for the next non-Invasion match
	ReturnToLobby = "ReturnToLobby", -- C->S: (); leave the match and wait in the lobby (DeployService)
	SaveSettings = "SaveSettings", -- C->S: { [settingId]: value }; sanitized by SettingsConfig, saved in the profile
	MatchState = "MatchState", -- server -> client: (state table)
	Notify = "Notify", -- server -> client: (kind, payload)
	-- Weapons / combat (owned by weapons thread; see docs/WEAPONS.md)
	WeaponAction = "WeaponAction", -- C->S: (action: "equip"|"reload"|"aim"|"charge"|"cancel", arg)
	WeaponFire = "WeaponFire", -- C->S: (payload table) shot intent; server validates everything
	WeaponThrow = "WeaponThrow", -- C->S: (origin: Vector3, aim: Vector3)
	WeaponState = "WeaponState", -- S->C: (inventory snapshot) after any authoritative change
	CombatFeedback = "CombatFeedback", -- S->C: (kind: "hit"|"kill"|"assist"|"damaged"|"death"|"unlock"|"medal"|"resupply"|"reject", data)
	KillFeed = "KillFeed", -- S->all: (entry table)
	ShotFx = "ShotFx", -- unreliable S->all: (shooter: Player, weaponId, origin, endpoints)
	ProjectileFx = "ProjectileFx", -- S->all: (action: "spawn"|"end"|"explode"|"zone"|"barrier", data)
	AbilityUse = "AbilityUse", -- C->S: (abilityId)
	RequestLoadout = "RequestLoadout", -- RemoteFunction C->S: (className) -> (ok, message)
	RequestWeaponSkin = "RequestWeaponSkin", -- RemoteFunction C->S: (weaponId, skinId) -> (ok, message)
	GetCareer = "GetCareer", -- RemoteFunction C->S: () -> career snapshot (own stats, counters, achievements, weapon stats)
	MeleeAttack = "MeleeAttack", -- C->S: (aim: Vector3 unit); S->all: (attackerModel, meleeId, hitPosition?)
	HitReaction = "HitReaction", -- unreliable S->all: (victim: Model, strength, fromDirection: Vector3, zone, staggered)
	UltimateUse = "UltimateUse", -- C->S: () request to fire the faction ultimate; S->all: (ultId, position, user)
}

-- Remote kind per name; anything not listed is a RemoteEvent. Keep in sync with Names.
Remotes.Kinds = {
	LookUpdate = "UnreliableRemoteEvent",
	ShotFx = "UnreliableRemoteEvent",
	HitReaction = "UnreliableRemoteEvent",
	RequestTeam = "RemoteFunction",
	RequestStrain = "RemoteFunction",
	RequestLoadout = "RemoteFunction",
	RequestWeaponSkin = "RemoteFunction",
	GetCareer = "RemoteFunction",
} :: { [string]: string }

local function getFolder(): Folder
	if IS_SERVER then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		return folder :: Folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local function get(name: string, className: string): Instance
	local folder = getFolder()
	local existing = folder:FindFirstChild(name)
	if existing then
		assert(existing.ClassName == className, `[Remotes] '{name}' exists as {existing.ClassName}, wanted {className}`)
		return existing
	end
	if IS_SERVER then
		local remote = Instance.new(className)
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	local remote = folder:WaitForChild(name, 10)
	if not remote then
		warn(`[Remotes] still waiting for remote '{name}' (is it in Remotes.Names / created by the server?)`)
		remote = folder:WaitForChild(name)
	end
	return remote :: Instance
end

-- Server: create every remote in Names up front so clients never wait on a remote
-- that is only created the first time the server happens to use it.
function Remotes.createAll()
	assert(IS_SERVER, "[Remotes] createAll is server-only")
	for _, name: string in Remotes.Names :: any do
		get(name, Remotes.Kinds[name] or "RemoteEvent")
	end
end

function Remotes.event(name: string): RemoteEvent
	return get(name, "RemoteEvent") :: RemoteEvent
end

function Remotes.unreliable(name: string): UnreliableRemoteEvent
	return get(name, "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

function Remotes.func(name: string): RemoteFunction
	return get(name, "RemoteFunction") :: RemoteFunction
end

return Remotes
