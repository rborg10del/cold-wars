--!strict
--[[
	BackdropController (ModuleScript, StarterPlayerScripts.Client.Controllers.BackdropController)

	The living chamber around each stage (D21, docs/OVERHAUL_PLAN.md §6). When the map changes
	(workspace.Map attribute MapName), it builds that map's backdrop locally from
	Client/World/Backdrops and animates it:
	- sway  (giant hairs, cilia beating in travelling waves)
	- flow  (blood cells streaming along vessels)
	- drift (airborne particles carried by the host's breath)
	- blink (eyelids on the face stage)
	- pulse (tissue that swells with the breath and throbs with the heartbeat)

	Client-only: nothing replicates, StreamingEnabled never unloads it, and the server pays
	nothing. Moving parts are updated with one workspace:BulkMoveTo per tick at
	BackdropConfig rates; the "Particles" setting off also freezes the backdrop motion.

	API:
		BackdropController:GetFolder(): Folder?
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Loader = require(Shared.Util.Loader)
local Backdrops = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("Backdrops"))

local BackdropController = {
	Priority = 60,
}

local MOVE_RATE = 30 -- Hz for sway/flow/drift
local PULSE_RATE = 15 -- Hz for size changes (more expensive than moves)

local folder: Folder? = nil
local moving: { any } = {}
local pulsing: { any } = {}
local parts: { BasePart } = {}
local cframes: { CFrame } = {}
local moveAccumulator = 0
local pulseAccumulator = 0
local clock = 0

function BackdropController:GetFolder(): Folder?
	return folder
end

local function clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(moving)
	table.clear(pulsing)
	table.clear(parts)
	table.clear(cframes)
end

local function build(mapName: string?)
	clear()
	if not mapName then
		return
	end
	local builder = (Backdrops :: any)[mapName]
	if not builder then
		return
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "Backdrop"
	newFolder.Parent = workspace
	folder = newFolder
	local items = builder(newFolder, Random.new(#mapName * 131))
	for _, item in items do
		if item.kind == "pulse" then
			table.insert(pulsing, item)
		else
			table.insert(moving, item)
			table.insert(parts, item.part)
			table.insert(cframes, item.part.CFrame)
		end
	end
	print(`[BackdropController] {mapName}: {#items} animated pieces`)
end

local function step(dt: number)
	if not folder then
		return
	end
	clock += dt
	moveAccumulator += dt
	pulseAccumulator += dt
	local ambience = Loader.get("AmbienceController")
	local breath = ambience:GetBreath()

	if moveAccumulator >= 1 / MOVE_RATE then
		moveAccumulator = 0
		local t = clock
		for i, item in moving do
			local kind = item.kind
			if kind == "sway" then
				local a = math.sin(t * item.speed * 2 * math.pi + item.phase) * item.angle
				local rot = if item.axis == "Z" then CFrame.Angles(0, 0, a) else CFrame.Angles(a, 0, 0)
				cframes[i] = item.pivot * rot * item.offset
			elseif kind == "flow" then
				local length = (item.to - item.from).Magnitude
				local u = (item.offset + t * item.speed / length) % 1
				local position = item.from:Lerp(item.to, u)
				cframes[i] = CFrame.lookAt(position, item.to) * (item.rotation or CFrame.identity)
			elseif kind == "blink" then
				-- Closed for ~0.25 s once per period (quick ease down and up).
				local x = ((t + item.offset * item.period) % item.period) / 0.25
				local closed = if x < 1 then math.sin(x * math.pi) else 0
				cframes[i] = item.open:Lerp(item.closed, closed)
			elseif kind == "drift" then
				local w = t * item.speed * 2 * math.pi + item.phase
				local r = item.radius
				local offset = Vector3.new(math.sin(w) * r.X, math.sin(w * 1.3 + 1) * r.Y, math.cos(w * 0.8) * r.Z)
				cframes[i] = CFrame.new(item.origin + offset + Vector3.new(0, breath * 0.15, -breath) * item.wind)
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	if pulseAccumulator >= 1 / PULSE_RATE then
		pulseAccumulator = 0
		local heart = ambience:GetHeartbeat()
		for _, item in pulsing do
			local scale = 1 + heart * item.heart + breath * item.breath
			local part = item.part :: BasePart
			local cf = part.CFrame
			local mask = item.axes or Vector3.one
			part.Size = item.size * (Vector3.one + mask * (scale - 1))
			part.CFrame = cf
		end
	end
end

function BackdropController:Start()
	local function watch(map: Instance)
		build(map:GetAttribute("MapName") :: string?)
		map:GetAttributeChangedSignal("MapName"):Connect(function()
			build(map:GetAttribute("MapName") :: string?)
		end)
	end
	local map = workspace:FindFirstChild("Map")
	if map then
		watch(map)
	else
		local connection: RBXScriptConnection
		connection = workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == "Map" and child:IsA("Folder") then
				connection:Disconnect()
				watch(child)
			end
		end)
	end
	RunService.PreRender:Connect(step)
end

return BackdropController
