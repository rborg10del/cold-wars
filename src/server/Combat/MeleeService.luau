--!strict
--[[
	MeleeService (ModuleScript, ServerScriptService.Server.Combat.MeleeService)
	Auto-loaded. Quick melee for players and bots (Shared/Weapons/Melee).

	Client sends MeleeAttack(aimDirection: Vector3). The server checks rate limit, alive,
	team, cooldown and that the aim is a unit vector, then picks the enemy closest to the
	aim inside the cone and range with clear line of sight from the attacker's eye, and
	applies damage through DamageService (backstab from behind). Every swing is broadcast
	MeleeAttack(attackerModel, meleeId, hitPosition?) for the swing/impact effects.

	API:
		MeleeService:Strike(character, team, aim, player?) -> Model?   -- also used by bots
		MeleeService:IsLocked(player) -> boolean   -- WeaponService refuses shots right after a swing
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Melee = require(Shared.Weapons.Melee)
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local CombatUtil = require(script.Parent.CombatUtil)

local MeleeService = { Priority = 45 }

local nextSwing: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local lockedUntil: { [Player]: number } = {}
local rate = CombatUtil.rateLimiter(4, 2)
local remote: RemoteEvent

function MeleeService:IsLocked(player: Player): boolean
	return os.clock() < (lockedUntil[player] or 0)
end

local function teamOfCharacter(character: Model): string?
	return CombatUtil.teamOf(character)
end

function MeleeService:Strike(character: Model, team: string?, aim: Vector3, player: Player?): Model?
	local def = Melee.forFaction(team)
	if not def or not CombatUtil.isAlive(character) then
		return nil
	end
	local now = os.clock()
	if now < (nextSwing[character] or 0) then
		return nil
	end
	nextSwing[character] = now + def.cooldown
	if player then
		lockedUntil[player] = now + def.lockout
	end
	local eye = CombatUtil.eyePosition(character)
	if not eye then
		return nil
	end

	local cosCone = math.cos(math.rad(def.coneDegrees))
	local best: Model? = nil
	local bestDot = -math.huge
	local bestRoot: BasePart? = nil
	for _, target in CombatUtil.targets() do
		if target == character or not CombatUtil.canDamage(team, target) then
			continue
		end
		local root = target:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end
		local offset = root.Position - eye
		local distance = offset.Magnitude
		if distance > def.range + Melee.BodySlack or distance < 1e-3 then
			continue
		end
		local dot = aim:Dot(offset.Unit)
		-- point-blank targets pass even when the aim is off-centre
		if dot < cosCone and distance > 2.5 then
			continue
		end
		if dot > bestDot then
			best, bestDot, bestRoot = target, dot, root
		end
	end

	local hitPosition: Vector3? = nil
	if best and bestRoot then
		local params = CombatUtil.worldParams({ character :: Instance, best :: Instance })
		local blocked = Workspace:Raycast(eye, bestRoot.Position - eye, params)
		if blocked then
			best = nil
		else
			local toVictim = bestRoot.Position - eye
			toVictim = Vector3.new(toVictim.X, 0, toVictim.Z)
			local look = bestRoot.CFrame.LookVector
			local backstab = toVictim.Magnitude > 1e-3
				and Vector3.new(look.X, 0, look.Z).Unit:Dot(toVictim.Unit) > Melee.BackstabDot
			hitPosition = bestRoot.Position
			Loader.get("DamageService"):ApplyDamage({
				attacker = player,
				attackerModel = if player then nil else character,
				victim = best,
				amount = if backstab then def.backstabDamage else def.damage,
				weaponId = def.id,
				zone = if backstab then "Back" else "Torso",
				position = bestRoot.Position,
				source = "Melee",
			})
		end
	end
	remote:FireAllClients(character, def.id, hitPosition)
	return best
end

function MeleeService:Init()
	-- server-side lookup does not yield (remotes exist before Init); bots may strike early
	remote = Remotes.event(Remotes.Names.MeleeAttack)
end

function MeleeService:Start()
	remote.OnServerEvent:Connect(function(player: Player, aim: any)
		if not rate(player) or not CombatUtil.isUnit(aim) then
			return
		end
		local character = player.Character
		if not character then
			return
		end
		local team = player:GetAttribute("Team")
		MeleeService:Strike(character, if type(team) == "string" then team else teamOfCharacter(character), aim, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lockedUntil[player] = nil
	end)
end

return MeleeService
