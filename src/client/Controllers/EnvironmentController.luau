--!strict
--[[
	EnvironmentController (ModuleScript, StarterPlayerScripts.Client.Controllers.EnvironmentController)

	Client-only environmental animation so maps feel alive, driven by
	CollectionService tags that map builders put on anchored parts. Everything
	happens locally (no replication cost; server copies stay still).

	Tags and their attributes:
	- "Sway":  parts bend around their base. Attributes: SwayAngle (deg, default 8),
	           SwaySpeed (Hz, default 0.6). Base = bottom of the part along its Y axis.
	           (cilia, nasal hairs, dendrites)
	- "Pulse": parts grow/shrink. Attributes: PulseScale (fraction, default 0.06),
	           PulseSpeed (Hz, default 0.8), PulseSync (bool: throb with the host
	           heartbeat from AmbienceController instead of a sine). (tissue, glands, cores, veins)
	- "Flow":  a part slides back and forth along its LookVector and loops.
	           Attributes: FlowDistance (studs, default 40), FlowSpeed (studs/s, default 20).
	           (red blood cells, electrical impulses)
	Only parts within ACTIVE_RADIUS of the camera are animated each frame.
	Colliding parts should not be tagged Sway/Flow (local movement would desync collisions).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Loader = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"):WaitForChild("Loader"))

local EnvironmentController = {
	Priority = 60,
}

local ACTIVE_RADIUS = 450

type Entry = {
	part: BasePart,
	base: CFrame,
	size: Vector3,
	phase: number,
	-- Cached attributes (read once when tagged; maps don't change them at runtime).
	a: number, -- SwayAngle (rad) / PulseScale / FlowDistance
	b: number, -- SwaySpeed / PulseSpeed / FlowSpeed
	sync: boolean, -- Pulse only: follow the host heartbeat (PulseSync)
}

local entries: { [string]: { [BasePart]: Entry } } = {
	Sway = {},
	Pulse = {},
	Flow = {},
}

local function attr(part: BasePart, name: string, default: number): number
	local value = part:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local function track(tag: string, instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local a, b
	if tag == "Sway" then
		a, b = math.rad(attr(instance, "SwayAngle", 8)), attr(instance, "SwaySpeed", 0.6)
	elseif tag == "Pulse" then
		a, b = attr(instance, "PulseScale", 0.06), attr(instance, "PulseSpeed", 0.8)
	else
		a, b = attr(instance, "FlowDistance", 40), attr(instance, "FlowSpeed", 20)
	end
	entries[tag][instance] = {
		part = instance,
		base = instance.CFrame,
		size = instance.Size,
		phase = math.random() * math.pi * 2,
		a = a,
		b = b,
		sync = instance:GetAttribute("PulseSync") == true,
	}
end

local function untrack(tag: string, instance: Instance)
	if instance:IsA("BasePart") then
		entries[tag][instance] = nil
	end
end

local UPDATE_RATE = 30 -- Hz; environmental motion doesn't need every frame
local lastStep = 0

local function step()
	local t = os.clock()
	if t - lastStep < 1 / UPDATE_RATE then
		return
	end
	lastStep = t
	local cameraPosition = workspace.CurrentCamera.CFrame.Position
	local radiusSq = ACTIVE_RADIUS * ACTIVE_RADIUS

	local function near(entry: Entry): boolean
		local d = entry.base.Position - cameraPosition
		return d:Dot(d) < radiusSq
	end

	local heartbeat = Loader.get("AmbienceController"):GetHeartbeat()

	for part, entry in entries.Sway do
		if near(entry) then
			local angle = entry.a * math.sin(t * entry.b * math.pi * 2 + entry.phase)
			local halfHeight = entry.size.Y / 2
			-- Rotate around the bottom of the part.
			local pivot = entry.base * CFrame.new(0, -halfHeight, 0)
			part.CFrame = pivot * CFrame.Angles(angle, 0, angle * 0.4) * CFrame.new(0, halfHeight, 0)
		end
	end

	for part, entry in entries.Pulse do
		if near(entry) then
			local wave = if entry.sync then heartbeat * 2 - 0.4 else math.sin(t * entry.b * math.pi * 2 + entry.phase)
			local s = 1 + entry.a * wave
			part.Size = entry.size * s
			part.CFrame = entry.base
		end
	end

	for part, entry in entries.Flow do
		if near(entry) then
			local distance = entry.a
			local speed = entry.b
			local offset = ((t * speed + entry.phase * distance) % distance) - distance / 2
			part.CFrame = entry.base * CFrame.new(0, 0, -offset)
		end
	end
end

function EnvironmentController:Start()
	for tag in entries do
		for _, instance in CollectionService:GetTagged(tag) do
			track(tag, instance)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
			track(tag, instance)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
			untrack(tag, instance)
		end)
	end
	RunService.RenderStepped:Connect(step)
end

return EnvironmentController
