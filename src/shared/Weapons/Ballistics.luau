--!strict
--[[
	Ballistics (ModuleScript, ReplicatedStorage.Shared.Weapons.Ballistics)

	Pure math shared by client prediction and server validation so both agree:
	  * Deterministic pellet spread from a seed (the client sends the seed + its
	    claimed spread; the server regenerates the exact same pellet rays).
	  * Projectile integration (gravity, bounces) used by the server simulation
	    and by every client's cosmetic copy.
	  * Hit-zone lookup and character lookup from a hit part.
]]

local Workspace = game:GetService("Workspace")

local CombatConfig = require(script.Parent.CombatConfig)

local Ballistics = {}

export type Zone = "Head" | "Body" | "Limb"

-- Returns a unit direction randomly inside a cone of `angleDeg` (half-angle) around `dir`.
local function coneDirection(dir: Vector3, angleDeg: number, rng: Random): Vector3
	if angleDeg <= 0 then
		return dir.Unit
	end
	local cf = CFrame.lookAt(Vector3.zero, dir)
	-- sqrt for uniform distribution over the cone's disc
	local r = math.tan(math.rad(angleDeg)) * math.sqrt(rng:NextNumber())
	local theta = rng:NextNumber() * math.pi * 2
	local local_ = Vector3.new(math.cos(theta) * r, math.sin(theta) * r, -1)
	return cf:VectorToWorldSpace(local_).Unit
end
Ballistics.coneDirection = coneDirection

--[[
	pelletDirections(aim, spreadDeg, pellets, seed)
	Single-pellet weapons put the shot inside the cone; multi-pellet weapons put the
	first pellet on a tighter inner cone so a perfectly-aimed shotgun always lands one
	pellet near the crosshair (feels fair, still random).
]]
function Ballistics.pelletDirections(aim: Vector3, spreadDeg: number, pellets: number, seed: number): { Vector3 }
	local rng = Random.new(seed)
	local dirs = table.create(pellets)
	for i = 1, pellets do
		local angle = spreadDeg
		if pellets > 1 and i == 1 then
			angle = spreadDeg * 0.25
		end
		dirs[i] = coneDirection(aim, angle, rng)
	end
	return dirs
end

-- Character model + humanoid for any descendant part, or nil.
function Ballistics.characterFromPart(part: Instance?): (Model?, Humanoid?)
	local current = part
	while current and current ~= Workspace do
		if current:IsA("Model") then
			local humanoid = current:FindFirstChildOfClass("Humanoid")
			if humanoid then
				return current, humanoid
			end
		end
		current = current.Parent
	end
	return nil, nil
end

--[[
	objectKind(part) -> ("Core", root) | ("Object", root) | (nil, nil)
	"Core"   = part (or an ancestor) carries attribute ObjectiveCore = true (ObjectiveService cores)
	"Object" = part lives in workspace.CombatObjects (barriers, traps) and has a Health attribute root
]]
function Ballistics.objectKind(part: Instance): (string?, Instance?)
	local current: Instance? = part
	local objects = Workspace:FindFirstChild("CombatObjects")
	while current and current ~= Workspace do
		if current:GetAttribute("ObjectiveCore") == true then
			return "Core", current
		end
		if objects and current.Parent == objects then
			return "Object", current
		end
		current = current.Parent
	end
	return nil, nil
end

function Ballistics.zoneForPart(part: BasePart): Zone
	local attr = part:GetAttribute("Hitzone")
	if attr == "Head" or attr == "Body" or attr == "Limb" then
		return attr
	end
	if CombatConfig.HeadPartNames[part.Name] then
		return "Head"
	end
	if CombatConfig.LimbPartNames[part.Name] then
		return "Limb"
	end
	return "Body"
end

export type ProjectileState = {
	position: Vector3,
	velocity: Vector3,
	gravityScale: number,
	radius: number,
	bouncesLeft: number,
	bounceDamping: number,
	explodeOnImpact: boolean,
	age: number,
}

export type StepResult = {
	hit: RaycastResult?,
	bounced: boolean,
	stopped: boolean, -- came to rest (throwables)
}

--[[
	stepProjectile(state, dt, params)
	Advances one step. Returns the RaycastResult if it struck something that should
	end its flight (impact, or a bounce budget exhausted). Bounces reflect velocity.
]]
function Ballistics.stepProjectile(state: ProjectileState, dt: number, params: RaycastParams): StepResult
	local gravity = Vector3.new(0, -Workspace.Gravity * state.gravityScale, 0)
	local startPos = state.position
	local velocity = state.velocity + gravity * dt
	local displacement = (state.velocity + velocity) * 0.5 * dt
	state.age += dt

	local result: StepResult = { hit = nil, bounced = false, stopped = false }
	if displacement.Magnitude < 1e-4 then
		state.velocity = velocity
		result.stopped = velocity.Magnitude < 1
		return result
	end

	local ray = Workspace:Spherecast(startPos, state.radius, displacement, params)
	if not ray then
		state.position = startPos + displacement
		state.velocity = velocity
		return result
	end

	local _, hum = Ballistics.characterFromPart(ray.Instance)
	if state.explodeOnImpact or hum ~= nil or state.bouncesLeft <= 0 then
		state.position = ray.Position + ray.Normal * state.radius
		state.velocity = velocity
		result.hit = ray
		return result
	end

	-- bounce
	state.bouncesLeft -= 1
	local reflected = velocity - 2 * velocity:Dot(ray.Normal) * ray.Normal
	state.velocity = reflected * state.bounceDamping
	state.position = ray.Position + ray.Normal * (state.radius + 0.05)
	result.bounced = true
	if state.velocity.Magnitude < 4 then
		state.velocity = Vector3.zero
		result.stopped = true
	end
	return result
end

-- Linear explosion falloff from center damage to edge damage. 0 outside radius.
function Ballistics.explosionDamage(distance: number, radius: number, damage: number, minDamage: number): number
	if distance > radius then
		return 0
	end
	local alpha = distance / radius
	return damage + (minDamage - damage) * alpha
end

return Ballistics
