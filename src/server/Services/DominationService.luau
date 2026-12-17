--!strict
--[[
	DominationService (ModuleScript, ServerScriptService.Server.Services.DominationService)

	Control points for the Domination mode. Each point has Progress in [-1, 1]:
	-1 = fully Immune, +1 = fully Pathogen, 0 = neutral. Players of one team
	standing in an uncontested point push Progress toward their side (faster
	with more players); owning a point (|Progress| = 1) scores PointsPerSecond
	for that team every second.

	Replicates like ObjectiveService, on ReplicatedStorage.Match.Objectives.<n>
	(Configuration): Id, Name, Kind = "Control", Order, Position, Radius,
	Progress (-1..1), Owner ("" | "Immune" | "Pathogen"), Contested,
	Active = true. Team scores: Match attributes ScoreImmune / ScorePathogen.

	API:
		DominationService:Begin(points)  -- points from a map's ControlPoints
		DominationService:Stop()
		DominationService.PointCaptured: Signal(def, team, playersInZone)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local TeamConfig = require(Shared.Config.TeamConfig)
local Signal = require(Shared.Util.Signal)

local Zones = require(script.Parent.Parent.Match.Zones)

local DominationService = {
	Priority = 31,
	PointCaptured = Signal.new(),
}

local TICK = 0.1

type Point = {
	def: any,
	state: Configuration,
	ring: BasePart,
	progress: number,
	owner: string,
}

local points: { Point } = {}
local running = false
local accumulator = 0
local scoreAccumulator = 0

local function objectivesFolder(): Folder
	return ReplicatedStorage:WaitForChild("Match"):WaitForChild("Objectives") :: Folder
end

local function makeRing(def: any): BasePart
	local ring = Instance.new("Part")
	ring.Name = `ControlRing_{def.Id}`
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.3, def.Radius * 2, def.Radius * 2)
	ring.CFrame = CFrame.new(def.Position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.ForceField
	ring.Color = Color3.new(1, 1, 1)
	ring.Parent = workspace:FindFirstChild("Map") or workspace
	return ring
end

local function playersIn(def: any): (number, number, { Player }, { Player })
	local o = Zones.occupants(def.Position, def.Radius, def.Height or 24)
	return o.Immune, o.Pathogen, o.ImmunePlayers, o.PathogenPlayers
end

local function setAttr(instance: Instance, name: string, value: any)
	if instance:GetAttribute(name) ~= value then
		instance:SetAttribute(name, value)
	end
end

local function tick(dt: number)
	local config = GameConfig.Domination
	local rate = 1 / config.CaptureTime
	for _, point in points do
		local immuneCount, pathogenCount, immune, pathogen = playersIn(point.def)
		local contested = immuneCount > 0 and pathogenCount > 0
		setAttr(point.state, "Contested", contested)
		setAttr(point.state, "Attackers", pathogenCount)
		setAttr(point.state, "Defenders", immuneCount)
		if not contested and (immuneCount > 0 or pathogenCount > 0) then
			local direction = if pathogenCount > 0 then 1 else -1
			local count = math.max(immuneCount, pathogenCount)
			local multiplier = math.min(1 + (count - 1) * GameConfig.CaptureExtraPlayerBonus, GameConfig.CaptureMaxMultiplier)
			point.progress = math.clamp(point.progress + direction * rate * multiplier * dt, -1, 1)

			local newOwner = point.owner
			if point.progress >= 1 then
				newOwner = "Pathogen"
			elseif point.progress <= -1 then
				newOwner = "Immune"
			elseif (point.owner == "Pathogen" and point.progress <= 0) or (point.owner == "Immune" and point.progress >= 0) then
				newOwner = "" -- neutralized
			end
			if newOwner ~= point.owner then
				point.owner = newOwner
				setAttr(point.state, "Owner", newOwner)
				if newOwner ~= "" then
					DominationService.PointCaptured:Fire(point.def, newOwner, if newOwner == "Pathogen" then pathogen else immune)
				end
			end
		end
		setAttr(point.state, "Progress", math.floor(point.progress * 100) / 100)
		local color = if point.owner ~= "" then TeamConfig.Teams[point.owner].Accent else Color3.new(1, 1, 1)
		point.ring.Color = if contested then Color3.fromRGB(255, 200, 40) else color
	end
end

local function score(match: Instance)
	local perSecond = GameConfig.Domination.PointsPerSecond
	for _, point in points do
		if point.owner ~= "" then
			local key = `Score{point.owner}`
			match:SetAttribute(key, ((match:GetAttribute(key) or 0) :: number) + perSecond)
		end
	end
end

function DominationService:Stop()
	running = false
	for _, point in points do
		point.ring:Destroy()
		point.state:Destroy()
	end
	table.clear(points)
end

function DominationService:Begin(defs: { any })
	self:Stop()
	local folder = objectivesFolder()
	folder:ClearAllChildren()
	for index, def in defs do
		local state = Instance.new("Configuration")
		state.Name = tostring(index)
		state:SetAttribute("Id", def.Id)
		state:SetAttribute("Name", def.Name)
		state:SetAttribute("Kind", "Control")
		state:SetAttribute("Order", index)
		state:SetAttribute("Position", def.Position)
		state:SetAttribute("Radius", def.Radius)
		state:SetAttribute("Progress", 0)
		state:SetAttribute("Owner", "")
		state:SetAttribute("Contested", false)
		state:SetAttribute("Active", true)
		state.Parent = folder
		table.insert(points, { def = def, state = state, ring = makeRing(def), progress = 0, owner = "" })
	end
	running = true
	-- Bots spread out: each team heads for a random point, re-picked periodically in Start.
end

function DominationService:Start()
	local match = ReplicatedStorage:WaitForChild("Match")
	RunService.Heartbeat:Connect(function(dt)
		if not running then
			return
		end
		accumulator += dt
		scoreAccumulator += dt
		if accumulator >= TICK then
			tick(accumulator)
			accumulator = 0
		end
		if scoreAccumulator >= 1 then
			scoreAccumulator -= 1
			score(match)
			-- Every ~15 s, send bots toward a point their team doesn't own.
			if math.random() < 1 / 15 and #points > 0 then
				for _, team in { "Immune", "Pathogen" } do
					local candidates = {}
					for _, point in points do
						if point.owner ~= team then
							table.insert(candidates, point)
						end
					end
					local pick = if #candidates > 0 then candidates[math.random(1, #candidates)] else points[math.random(1, #points)]
					Zones.setBotGoal(team, pick.def.Position)
				end
			end
		end
	end)
end

return DominationService
