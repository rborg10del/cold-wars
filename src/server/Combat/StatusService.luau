--!strict
--[[
	StatusService (ModuleScript, ServerScriptService.Server.Combat.StatusService)
	Auto-loaded. Applies and ticks status effects defined in Shared/Weapons/StatusEffects.

	API:
		StatusService:Apply(character, kind, duration, stacks?, source?: Player, sourceId?: string)
		StatusService:Cleanse(character, negativeOnly?: boolean)
		StatusService:Has(character, kind) -> boolean

	Replicated character attributes (read by clients / movement):
		Status_<Kind>          number of stacks (removed when it expires)
		StatusSpeedMultiplier  product of active slows (1 when none)
		DamageTakenMultiplier  product of active damage-taken modifiers (read by DamageService)
		RevealedTo             team name that sees this character outlined (Opsonized), or nil
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local StatusEffects = require(Shared.Weapons.StatusEffects)
local CombatUtil = require(script.Parent.CombatUtil)
local Loader = require(Shared.Util.Loader)

local StatusService = { Priority = 35 }

type Active = {
	stacks: number,
	expires: number,
	source: Player?,
	sourceId: string,
	sourceTeam: string?,
}

local active: { [Model]: { [string]: Active } } = setmetatable({}, { __mode = "k" }) :: any
local POSITIVE = { Mutated = true, Boosted = true }

local function publish(character: Model)
	local list: { [string]: Active } = active[character] or {}
	local speed, taken = 1, 1
	local revealedTo: string? = nil
	for kind, entry in list do
		local def = StatusEffects[kind]
		if def then
			speed *= def.speedMultiplier or 1
			taken *= def.damageTakenMultiplier or 1
			if def.revealed then
				revealedTo = entry.sourceTeam
			end
		end
	end
	character:SetAttribute("StatusSpeedMultiplier", speed)
	character:SetAttribute("DamageTakenMultiplier", taken)
	character:SetAttribute("RevealedTo", revealedTo)
end

function StatusService:Apply(
	character: Model,
	kind: string,
	duration: number,
	stacks: number?,
	source: Player?,
	sourceId: string?
)
	local def = StatusEffects[kind]
	if not def or not CombatUtil.isAlive(character) then
		return
	end
	if character:GetAttribute("SpawnProtected") and not POSITIVE[kind] then
		return
	end
	local list = active[character]
	if not list then
		list = {}
		active[character] = list
	end
	local entry = list[kind]
	local now = os.clock()
	local sourceTeam = if source then source:GetAttribute("Team") else nil
	if entry then
		entry.stacks = math.min(entry.stacks + (stacks or 1), def.maxStacks or 1)
		entry.expires = math.max(entry.expires, now + duration)
		entry.source = source or entry.source
		entry.sourceTeam = (if type(sourceTeam) == "string" then sourceTeam else nil) or entry.sourceTeam
	else
		entry = {
			stacks = math.min(stacks or 1, def.maxStacks or 1),
			expires = now + duration,
			source = source,
			sourceId = sourceId or kind,
			sourceTeam = if type(sourceTeam) == "string" then sourceTeam else nil,
		}
		list[kind] = entry
	end
	character:SetAttribute("Status_" .. kind, entry.stacks)
	publish(character)
end

function StatusService:Has(character: Model, kind: string): boolean
	local list = active[character]
	return list ~= nil and list[kind] ~= nil
end

function StatusService:Cleanse(character: Model, negativeOnly: boolean?)
	local list = active[character]
	if not list then
		return
	end
	for kind in list do
		if not (negativeOnly and POSITIVE[kind]) then
			list[kind] = nil
			character:SetAttribute("Status_" .. kind, nil)
		end
	end
	publish(character)
end

function StatusService:Start()
	local DamageService = Loader.get("DamageService")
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
		for character, list in active do
			if not CombatUtil.isAlive(character) then
				active[character] = nil
				continue
			end
			local changed = false
			for kind, entry in list do
				local def = StatusEffects[kind]
				if def and def.dps and def.dps > 0 then
					DamageService:ApplyDamage({
						attacker = if entry.source and entry.source.Parent then entry.source else nil,
						victim = character,
						amount = def.dps * entry.stacks * step,
						weaponId = entry.sourceId,
						source = "Status",
						silent = true,
					})
				end
				if now >= entry.expires then
					list[kind] = nil
					character:SetAttribute("Status_" .. kind, nil)
					changed = true
				end
			end
			if changed then
				publish(character)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			active[player.Character] = nil
		end
	end)
end

return StatusService
