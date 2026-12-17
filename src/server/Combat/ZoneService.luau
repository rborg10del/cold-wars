--!strict
--[[
	ZoneService (ModuleScript, ServerScriptService.Server.Combat.ZoneService)
	Auto-loaded. Lingering area effects: Toxic Cloud, Acid Pool, Antibiotic Haze,
	Vitamin Haze, trap bursts. Ticks 4x per second: damages enemies of the zone's
	owner team, applies the zone's status, heals allies when healAllies is set.
	Clients get one "zone" event (position, radius, duration, kind) and draw it.

	API:
		ZoneService:Create(owner: Player?, ownerTeam: string?, sourceId, position, spec: ZoneSpec) -> id
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Net.Remotes)
local Loader = require(Shared.Util.Loader)
local WeaponTypes = require(Shared.Weapons.WeaponTypes)
local CombatUtil = require(script.Parent.CombatUtil)

local ZoneService = { Priority = 46 }

type Zone = {
	id: number,
	owner: Player?,
	team: string?,
	sourceId: string,
	position: Vector3,
	spec: WeaponTypes.ZoneSpec,
	expires: number,
}

local zones: { [number]: Zone } = {}
local nextId = 0
local fxRemote: RemoteEvent

function ZoneService:Create(
	owner: Player?,
	ownerTeam: string?,
	sourceId: string,
	position: Vector3,
	spec: WeaponTypes.ZoneSpec
): number
	nextId += 1
	zones[nextId] = {
		id = nextId,
		owner = owner,
		team = ownerTeam,
		sourceId = sourceId,
		position = position,
		spec = spec,
		expires = os.clock() + spec.duration,
	}
	fxRemote:FireAllClients("zone", {
		id = nextId,
		kind = spec.kind,
		position = position,
		radius = spec.radius,
		duration = spec.duration,
		team = ownerTeam,
		blocksVision = spec.blocksVision,
	})
	return nextId
end

function ZoneService:Init()
	fxRemote = Remotes.event(Remotes.Names.ProjectileFx)
end

function ZoneService:Start()
	local DamageService = Loader.get("DamageService")
	local StatusService = Loader.get("StatusService")
	local TICK = 0.25
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < TICK then
			return
		end
		local step = acc
		acc = 0
		local now = os.clock()
		if next(zones) == nil then
			return
		end
		local targets = CombatUtil.targets()
		for id, zone in zones do
			if now >= zone.expires then
				zones[id] = nil
				continue
			end
			local spec = zone.spec
			for _, character in targets do
				local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root then
					continue
				end
				local offset = root.Position - zone.position
				-- squashed cylinder test: generous vertically so pools still hit standing players
				if
					Vector3.new(offset.X, 0, offset.Z).Magnitude > spec.radius
					or math.abs(offset.Y) > spec.radius * 0.75
				then
					continue
				end
				local enemy = CombatUtil.canDamage(zone.team, character)
					and not (zone.owner and zone.owner.Character == character)
				if enemy then
					if spec.dps > 0 then
						DamageService:ApplyDamage({
							attacker = if zone.owner and zone.owner.Parent then zone.owner else nil,
							victim = character,
							amount = spec.dps * step,
							weaponId = zone.sourceId,
							source = "Zone",
							position = zone.position,
							silent = true,
						})
					end
					if spec.status then
						StatusService:Apply(
							character,
							spec.status.kind,
							spec.status.duration,
							spec.status.stacks,
							zone.owner,
							zone.sourceId
						)
					end
				elseif spec.healAllies and CombatUtil.teamOf(character) == zone.team then
					DamageService:Heal(character, spec.healAllies * step)
				end
			end
		end
	end)
end

return ZoneService
