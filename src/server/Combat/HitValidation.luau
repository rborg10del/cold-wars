--!strict
--[[
	HitValidation (ModuleScript, ServerScriptService.Server.Combat.HitValidation)
	Helper (not auto-loaded). Decides whether a client's hitscan hit claim is believable.

	A claim is { part: BasePart, pos: Vector3, i: pellet index }. The server already
	regenerated the pellet ray from the shot seed, so `dir` here is server-derived.

	Checks, in order (any failure rejects the claim):
	  1. part is a live, damageable character part (not the shooter, not a teammate)
	  2. pos lies on the ray (within RayTolerance) and within weapon maxRange
	  3. pos lies inside the target part at its current position or at any recorded
	     position within the rewind window (lag compensation)
	  4. nothing in the world blocks origin -> pos (walls, barriers)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ballistics = require(ReplicatedStorage.Shared.Weapons.Ballistics)
local CombatConfig = require(ReplicatedStorage.Shared.Weapons.CombatConfig)
local CombatUtil = require(script.Parent.CombatUtil)

local HitValidation = {}

export type Result = {
	character: Model,
	humanoid: Humanoid,
	zone: Ballistics.Zone,
	distance: number,
	position: Vector3,
}

local function pointInPart(localPoint: Vector3, size: Vector3, tolerance: number): boolean
	local half = size * 0.5 + Vector3.one * tolerance
	return math.abs(localPoint.X) <= half.X and math.abs(localPoint.Y) <= half.Y and math.abs(localPoint.Z) <= half.Z
end

-- Returns (result?, reason?)
function HitValidation.validate(
	shooter: Player,
	shooterTeam: string?,
	maxRange: number,
	origin: Vector3,
	dir: Vector3,
	claim: any,
	history: any -- PositionHistoryService
): (Result?, string?)
	local cfg = CombatConfig.Validation
	if type(claim) ~= "table" then
		return nil, "bad claim"
	end
	local part = claim.part
	local pos = claim.pos
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") or not CombatUtil.isVector3(pos) then
		return nil, "bad claim types"
	end

	local character, humanoid = Ballistics.characterFromPart(part)
	if not character or not humanoid or humanoid.Health <= 0 then
		return nil, "not a live target"
	end
	if character == shooter.Character then
		return nil, "self hit"
	end
	if not CombatUtil.canDamage(shooterTeam, character) then
		return nil, "teammate"
	end

	-- 2. on the ray, in range
	local toPos = pos - origin
	local along = toPos:Dot(dir)
	if along < 0 or along > maxRange + 5 then
		return nil, "out of range"
	end
	local perpendicular = (toPos - dir * along).Magnitude
	if perpendicular > cfg.RayTolerance then
		return nil, "off ray"
	end

	-- 3. inside the (possibly rewound) hitbox
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, "no root"
	end
	local relative = root.CFrame:ToObjectSpace(part.CFrame)
	local ping = math.clamp(shooter:GetNetworkPing() * 2 + 0.1, 0.1, cfg.MaxRewind)
	local matched = false
	for _, sample in history:Samples(character, ping) do
		local partCf = sample.cf * relative
		if pointInPart(partCf:PointToObjectSpace(pos), part.Size, cfg.HitboxTolerance) then
			matched = true
			break
		end
	end
	if not matched then
		return nil, "hitbox mismatch"
	end

	-- 4. line of sight through the world
	local params = CombatUtil.worldParams()
	local block = workspace:Raycast(origin, dir * math.max(along - 0.5, 0), params)
	if block then
		return nil, "blocked by " .. block.Instance.Name
	end

	return {
		character = character,
		humanoid = humanoid,
		zone = Ballistics.zoneForPart(part),
		distance = along,
		position = pos,
	},
		nil
end

return HitValidation
