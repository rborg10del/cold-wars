--!strict
--[[
	CombatUtil (ModuleScript, ServerScriptService.Server.Combat.CombatUtil)
	Helper (not auto-loaded). Team lookups, target enumeration, per-player rate limiting,
	and the shared RaycastParams used for world line-of-sight checks.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Weapons.CombatConfig)

local CombatUtil = {}

-- Folders for server-spawned combat objects. "CombatNPCs" holds damageable non-player
-- characters (training dummies, decoys). "CombatObjects" holds barriers and traps.
-- "CombatFx" holds cosmetic parts and is excluded from every combat raycast.
local function folder(name: string): Folder
	local f = Workspace:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = Workspace
	end
	return f :: Folder
end
CombatUtil.folder = folder

function CombatUtil.teamOf(character: Instance?): string?
	if not character then
		return nil
	end
	if character:IsA("Model") then
		local player = Players:GetPlayerFromCharacter(character)
		if player then
			local team = player:GetAttribute("Team")
			if type(team) == "string" then
				return team
			end
		end
	end
	local attr = character:GetAttribute("Team")
	return if type(attr) == "string" then attr else nil
end

-- True when `attackerTeam` may damage `victim`. Self-damage is handled by callers.
function CombatUtil.canDamage(attackerTeam: string?, victim: Instance): boolean
	if CombatConfig.FriendlyFire then
		return true
	end
	local victimTeam = CombatUtil.teamOf(victim)
	if attackerTeam == nil or victimTeam == nil then
		return true
	end
	return attackerTeam ~= victimTeam
end

function CombatUtil.isAlive(character: Model?): boolean
	if not character or not character.Parent then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- All damageable character models: player characters + NPCs in workspace.CombatNPCs.
-- Built once per frame and shared (bots, explosions, zones and history all ask every frame).
-- Read-only for callers; a target may have died earlier in the same frame, so re-check
-- health before acting (DamageService already does).
local frame = 0
local cachedFrame = -1
local cachedTargets: { Model } = {}
RunService.Heartbeat:Connect(function()
	frame += 1
end)

function CombatUtil.targets(): { Model }
	if cachedFrame == frame then
		return cachedTargets
	end
	local list = {}
	for _, player in Players:GetPlayers() do
		local c = player.Character
		if c and CombatUtil.isAlive(c) then
			table.insert(list, c)
		end
	end
	for _, npc in folder("CombatNPCs"):GetChildren() do
		if npc:IsA("Model") and CombatUtil.isAlive(npc) then
			table.insert(list, npc)
		end
	end
	cachedFrame = frame
	cachedTargets = list
	return list
end

-- Head position used to validate shot origins.
function CombatUtil.eyePosition(character: Model): Vector3?
	local head = character:FindFirstChild("Head") :: BasePart?
	if head then
		return head.Position
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position + Vector3.new(0, 1.5, 0) else nil
end

-- World-only raycast params: ignores every character, NPC and cosmetic effect
-- (barriers in CombatObjects still block). The common no-extras case is cached for a few
-- frames because it is used for every shot, claim and explosion.
local cachedParams: RaycastParams? = nil
local cachedAt = -math.huge
local CACHE_TIME = 0.2

function CombatUtil.worldParams(extraExclude: { Instance }?): RaycastParams
	if not extraExclude then
		local now = os.clock()
		if cachedParams and now - cachedAt < CACHE_TIME then
			return cachedParams
		end
		cachedAt = now
		cachedParams = CombatUtil.buildWorldParams(nil)
		return cachedParams :: RaycastParams
	end
	return CombatUtil.buildWorldParams(extraExclude)
end

function CombatUtil.buildWorldParams(extraExclude: { Instance }?): RaycastParams
	local exclude: { Instance } = { folder("CombatFx") }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	table.insert(exclude, folder("CombatNPCs"))
	if extraExclude then
		for _, inst in extraExclude do
			table.insert(exclude, inst)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

--[[
	Token-bucket rate limiter keyed by player.
		local allow = CombatUtil.rateLimiter(rate, burst)
		if not allow(player) then return end
]]
function CombatUtil.rateLimiter(rate: number, burst: number): (Player) -> boolean
	local buckets: { [Player]: { tokens: number, last: number } } = {}
	Players.PlayerRemoving:Connect(function(p)
		buckets[p] = nil
	end)
	return function(player: Player): boolean
		local now = os.clock()
		local b = buckets[player]
		if not b then
			b = { tokens = burst, last = now }
			buckets[player] = b
		end
		b.tokens = math.min(burst, b.tokens + (now - b.last) * rate)
		b.last = now
		if b.tokens < 1 then
			return false
		end
		b.tokens -= 1
		return true
	end
end

-- Type guards for remote payloads (never trust client types).
function CombatUtil.isVector3(v: any): boolean
	return typeof(v) == "Vector3" and v == v and v.Magnitude < 1e6
end

function CombatUtil.isUnit(v: any): boolean
	return CombatUtil.isVector3(v) and math.abs(v.Magnitude - 1) < 0.05
end

function CombatUtil.isFiniteNumber(n: any): boolean
	return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

return CombatUtil
