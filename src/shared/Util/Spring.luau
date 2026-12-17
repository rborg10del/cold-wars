--!strict
--[[
	Spring (ModuleScript, ReplicatedStorage.Shared.Util.Spring)
	Critically/under-damped spring on a Vector3. Used for camera kicks, recoil, sway.

		local s = Spring.new(stiffness, damping)
		s:Impulse(Vector3.new(2, 0, 0))
		local offset = s:Update(dt) -- returns current position
]]

local Spring = {}
Spring.__index = Spring

export type Spring = typeof(setmetatable(
	{} :: {
		Position: Vector3,
		Velocity: Vector3,
		Target: Vector3,
		Stiffness: number,
		Damping: number,
	},
	Spring
))

function Spring.new(stiffness: number, damping: number): Spring
	return setmetatable({
		Position = Vector3.zero,
		Velocity = Vector3.zero,
		Target = Vector3.zero,
		Stiffness = stiffness,
		Damping = damping,
	}, Spring)
end

function Spring.Impulse(self: Spring, velocity: Vector3)
	self.Velocity += velocity
end

function Spring.Update(self: Spring, dt: number): Vector3
	-- Sub-step for stability at low frame rates.
	local steps = math.max(1, math.ceil(dt / (1 / 120)))
	local h = dt / steps
	for _ = 1, steps do
		local force = (self.Target - self.Position) * self.Stiffness - self.Velocity * self.Damping
		self.Velocity += force * h
		self.Position += self.Velocity * h
	end
	return self.Position
end

return Spring
