--!strict
--[[
	ProjectileService (ModuleScript, ServerScriptService.Server.Combat.ProjectileService)
	Auto-loaded. Authoritative simulation of launcher rounds, cannon orbs and grenades.
	Projectiles are pure data stepped on Heartbeat with sphere-casts (no physics parts,
	nothing replicated per frame). Clients get one "spawn" event and simulate an
	identical cosmetic copy with Shared/Weapons/Ballistics, then a terminal "explode"/"end".

	API:
		ProjectileService:Launch(owner: Player, def, origin, velocity, seq?) -> id
		ProjectileService:LaunchFromBot(model, team, def, origin, velocity, damageScale?) -> id
			Same round fired by a BotService NPC: kill credit goes to the bot model.
		ProjectileService:Explode(owner: Player?, ownerTeam, weaponId, position, spec, bonusVsTag?)
			Radius damage with line-of-sight and falloff; also used by abilities.
		ProjectileService:DamageObject(part, amount, attackerTeam) -> boolean
			Damages destructible combat objects (barriers, traps) that carry a "Health" attribute.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local CombatConfig = require(Shared.Weapons.CombatConfig)
local Ballistics = require(Shared.Weapons.Ballistics)
local WeaponTypes = require(Shared.Weapons.WeaponTypes)
local CombatUtil = require(script.Parent.CombatUtil)

type WeaponDef = WeaponTypes.WeaponDef

local ProjectileService = { Priority = 45 }

type Projectile = {
	id: number,
	owner: Player?,
	ownerTeam: string?,
	ownerCharacter: Model?,
	ownerModel: Model?, -- bot shooter (no Player)
	damageScale: number,
	weaponId: string,
	spec: WeaponTypes.ProjectileSpec,
	explosion: WeaponTypes.ExplosionSpec?,
	bonusVsTag: { tag: string, multiplier: number }?,
	state: Ballistics.ProjectileState,
	fuseAt: number?,
	dieAt: number,
	isChild: boolean,
}

local projectiles: { [number]: Projectile } = {}
local count = 0
local nextId = 0
local fxRemote: RemoteEvent

local function teamOfPlayer(player: Player?): string?
	if not player then
		return nil
	end
	local t = player:GetAttribute("Team")
	return if type(t) == "string" then t else nil
end

local function makeParams(p: Projectile): RaycastParams
	local exclude: { Instance } = { CombatUtil.folder("CombatFx") }
	if p.ownerCharacter then
		table.insert(exclude, p.ownerCharacter)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

function ProjectileService:DamageObject(part: Instance, amount: number, attackerTeam: string?): boolean
	local object: Instance? = part
	while object and object.Parent ~= CombatUtil.folder("CombatObjects") do
		object = object.Parent
	end
	if not object then
		return false
	end
	local hp = object:GetAttribute("Health")
	if type(hp) ~= "number" then
		return false
	end
	local team = object:GetAttribute("Team")
	if attackerTeam and team == attackerTeam and not CombatConfig.FriendlyFire then
		return false
	end
	hp -= amount
	object:SetAttribute("Health", hp)
	if hp <= 0 then
		object:Destroy()
	end
	return true
end

function ProjectileService:Explode(
	owner: Player?,
	ownerTeam: string?,
	weaponId: string,
	position: Vector3,
	spec: WeaponTypes.ExplosionSpec,
	bonusVsTag: { tag: string, multiplier: number }?,
	unstable: number?,
	attackerModel: Model?,
	damageScale: number?
)
	local DamageService = Loader.get("DamageService")
	local StatusService = Loader.get("StatusService")
	local roll = 1
	if unstable and unstable > 0 then
		roll = 1 + (math.random() * 2 - 1) * unstable
	end
	local params = CombatUtil.worldParams()
	for _, character in CombatUtil.targets() do
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			continue
		end
		local distance = math.max(0, (root.Position - position).Magnitude - 1.5)
		if distance > spec.radius then
			continue
		end
		if CombatConfig.ExplosionLosCheck then
			local head = character:FindFirstChild("Head") :: BasePart?
			local blocked = Workspace:Raycast(position, root.Position - position, params) ~= nil
			if blocked and head then
				blocked = Workspace:Raycast(position, head.Position - position, params) ~= nil
			end
			if blocked then
				continue
			end
		end
		local isSelf = (owner ~= nil and owner.Character == character)
			or (attackerModel ~= nil and attackerModel == character)
		if not isSelf and not CombatUtil.canDamage(ownerTeam, character) then
			continue
		end
		local amount = Ballistics.explosionDamage(distance, spec.radius, spec.damage, spec.minDamage)
			* roll
			* (damageScale or 1)
		if isSelf then
			amount *= spec.selfDamageMultiplier or 0.5
		end
		if bonusVsTag and character:GetAttribute("PathogenType") == bonusVsTag.tag then
			amount *= bonusVsTag.multiplier
		end
		local _, killed = DamageService:ApplyDamage({
			attacker = owner,
			attackerModel = attackerModel,
			victim = character,
			amount = amount,
			weaponId = weaponId,
			zone = "Body",
			source = "Explosion",
			position = position,
		})
		if spec.status and not killed and not isSelf then
			StatusService:Apply(character, spec.status.kind, spec.status.duration, spec.status.stacks, owner, weaponId)
		end
	end
	-- objective cores in range (attackers only; ObjectiveService enforces the team)
	if owner then
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Exclude
		overlap.FilterDescendantsInstances = { CombatUtil.folder("CombatFx") }
		local hitCore = false
		for _, part in Workspace:GetPartBoundsInRadius(position, spec.radius, overlap) do
			if not hitCore and Ballistics.objectKind(part) == "Core" then
				hitCore = true
				local ok, ObjectiveService = pcall(Loader.get, "ObjectiveService")
				if ok and ObjectiveService then
					ObjectiveService:DamageCore(owner, spec.damage * roll)
				end
			end
		end
	end
	-- destructible objects in range
	for _, object in CombatUtil.folder("CombatObjects"):GetChildren() do
		local pivot = if object:IsA("Model")
			then object:GetPivot().Position
			elseif object:IsA("BasePart") then object.Position
			else nil
		if pivot and (pivot - position).Magnitude <= spec.radius + 2 then
			self:DamageObject(object, spec.damage * 0.6, ownerTeam)
		end
	end
end

local function spawnProjectile(
	owner: Player?,
	weaponId: string,
	spec: WeaponTypes.ProjectileSpec,
	explosion: WeaponTypes.ExplosionSpec?,
	bonusVsTag: any,
	origin: Vector3,
	velocity: Vector3,
	fuse: number?,
	isChild: boolean,
	seq: number?,
	botModel: Model?,
	botTeam: string?,
	damageScale: number?
): number
	if count >= CombatConfig.Projectiles.MaxActive then
		return -1
	end
	nextId += 1
	local now = os.clock()
	local p: Projectile = {
		id = nextId,
		owner = owner,
		ownerTeam = botTeam or teamOfPlayer(owner),
		ownerCharacter = botModel or (if owner then owner.Character else nil),
		ownerModel = botModel,
		damageScale = damageScale or 1,
		weaponId = weaponId,
		spec = spec,
		explosion = explosion,
		bonusVsTag = bonusVsTag,
		state = {
			position = origin,
			velocity = velocity,
			gravityScale = spec.gravityScale,
			radius = spec.radius,
			bouncesLeft = if isChild then 3 else spec.bounces or 0,
			bounceDamping = spec.bounceDamping or 0.45,
			explodeOnImpact = if isChild then false else spec.explodeOnImpact ~= false,
			age = 0,
		},
		fuseAt = if fuse then now + fuse else nil,
		dieAt = now + math.min(spec.lifetime or 6, CombatConfig.Projectiles.MaxLifetime),
		isChild = isChild,
	}
	projectiles[p.id] = p
	count += 1
	fxRemote:FireAllClients("spawn", {
		id = p.id,
		weaponId = weaponId,
		origin = origin,
		velocity = velocity,
		owner = owner or botModel,
		seq = seq,
		child = isChild,
		fuse = fuse,
	})
	return p.id
end

function ProjectileService:Launch(
	owner: Player,
	def: WeaponDef,
	origin: Vector3,
	velocity: Vector3,
	seq: number?
): number
	local spec = def.projectile :: WeaponTypes.ProjectileSpec
	-- Inherit a little of the thrower's velocity so grenades feel physical while moving.
	local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and def.kind == "Throwable" then
		velocity += root.AssemblyLinearVelocity * 0.5
	end
	return spawnProjectile(owner, def.id, spec, spec.explosion, def.bonusVsTag, origin, velocity, spec.fuse, false, seq)
end

function ProjectileService:LaunchFromBot(
	model: Model,
	team: string,
	def: WeaponDef,
	origin: Vector3,
	velocity: Vector3,
	damageScale: number?
): number
	local spec = def.projectile :: WeaponTypes.ProjectileSpec
	return spawnProjectile(
		nil,
		def.id,
		spec,
		spec.explosion,
		def.bonusVsTag,
		origin,
		velocity,
		spec.fuse,
		false,
		nil,
		model,
		team,
		damageScale
	)
end

local function detonate(p: Projectile, position: Vector3, hit: RaycastResult?)
	projectiles[p.id] = nil
	count -= 1
	local spec = p.spec

	-- direct hit bonus
	if hit and spec.directDamage and not p.isChild then
		local character = Ballistics.characterFromPart(hit.Instance)
		if character and character ~= p.ownerCharacter then
			Loader.get("DamageService"):ApplyDamage({
				attacker = p.owner,
				attackerModel = p.ownerModel,
				victim = character,
				amount = spec.directDamage * p.damageScale,
				weaponId = p.weaponId,
				zone = Ballistics.zoneForPart(hit.Instance :: BasePart),
				source = "Bullet",
				position = position,
			})
		elseif not character then
			ProjectileService:DamageObject(hit.Instance, spec.directDamage, p.ownerTeam)
		end
	end

	if p.explosion then
		ProjectileService:Explode(
			p.owner,
			p.ownerTeam,
			p.weaponId,
			position,
			p.explosion,
			p.bonusVsTag,
			if p.isChild then nil else spec.unstable,
			p.ownerModel,
			p.damageScale
		)
	end

	local normal = if hit then hit.Normal else Vector3.yAxis
	fxRemote:FireAllClients("explode", {
		id = p.id,
		weaponId = p.weaponId,
		position = position,
		normal = normal,
		radius = if p.explosion then p.explosion.radius else 2,
		child = p.isChild,
	})

	if p.isChild then
		return
	end
	if spec.zone then
		Loader.get("ZoneService"):Create(p.owner, p.ownerTeam, p.weaponId, position, spec.zone)
	end
	if spec.split then
		local split = spec.split
		local rng = Random.new()
		local up = if normal.Y > 0.3 then normal else Vector3.yAxis
		for _ = 1, split.count do
			local dir = Ballistics.coneDirection(up, split.spreadDeg, rng)
			spawnProjectile(
				p.owner,
				p.weaponId,
				spec,
				split.explosion,
				p.bonusVsTag,
				position + up * 0.5,
				dir * spec.speed * split.speedMultiplier,
				split.fuse,
				true,
				nil,
				p.ownerModel,
				p.ownerTeam,
				p.damageScale
			)
		end
	end
end

function ProjectileService:Init()
	fxRemote = Remotes.event(Remotes.Names.ProjectileFx)
end

function ProjectileService:Start()
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local maxStep = CombatConfig.Projectiles.MaxStep
		for id, p in projectiles do
			if p.fuseAt and now >= p.fuseAt then
				detonate(p, p.state.position, nil)
				continue
			end
			if now >= p.dieAt then
				if p.explosion and (p.spec.fuse or p.isChild) then
					detonate(p, p.state.position, nil)
				else
					projectiles[id] = nil
					count -= 1
					fxRemote:FireAllClients("end", { id = id })
				end
				continue
			end
			local params = makeParams(p)
			local remaining = dt
			while remaining > 0 and projectiles[id] do
				local h = math.min(remaining, maxStep)
				remaining -= h
				local result = Ballistics.stepProjectile(p.state, h, params)
				if result.hit then
					if p.fuseAt then
						-- fused rounds (grenades, bomblets) stick on a character/no bounces left and wait for fuse
						p.state.velocity = Vector3.zero
					else
						detonate(p, p.state.position, result.hit)
					end
					break
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		for _, p in projectiles do
			if p.owner == player then
				p.owner = nil
			end
		end
	end)
end

return ProjectileService
