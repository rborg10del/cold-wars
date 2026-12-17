--!strict
--[[
	ObjectiveService (ModuleScript, ServerScriptService.Server.Services.ObjectiveService)

	Runs a stage's ordered objectives. Attackers must complete them one at a time.
	Kinds:
	- "Capture": a cylindrical zone. Attackers inside with no defenders inside
	  raise progress (faster with more attackers); contested = frozen; empty =
	  slow decay. 100% = captured and locked.
	- "Core": a destructible objective with health. Attackers standing in its
	  zone drain it, and weapons can damage it via ObjectiveService:DamageCore.

	State replicates through attributes (no remotes needed) on
	ReplicatedStorage.Match.Objectives.<index> (Configuration):
		Id, Name, Kind, Order, Position (Vector3), Radius,
		Progress (0..1), Contested (bool), Captured (bool), Active (bool),
		Health, MaxHealth (Core only), Attackers, Defenders (counts in zone)

	Map objective definition (from a map's build()):
		{ Id = "A", Name = "Hair Follicle", Kind = "Capture" | "Core",
		  Position = Vector3, Radius = number, Height = number?,
		  Visual = BasePart? (Core: the part that explodes),
		  SpawnsAfter = { Immune = {CFrame}, Pathogen = {CFrame} }? }

	API:
		ObjectiveService:Begin(objectives, attackingTeam)
		ObjectiveService:Stop()
		ObjectiveService:DamageCore(player, amount)  -- weapons: validates attacker + active core
		ObjectiveService:GetActive(): (index, def)?
		ObjectiveService.ObjectiveCompleted: Signal(index, def, attackersInZone: {Player})
		ObjectiveService.AllCompleted: Signal()
		ObjectiveService.CoreDamaged: Signal(index, health, maxHealth)
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local TeamConfig = require(Shared.Config.TeamConfig)
local Signal = require(Shared.Util.Signal)

local ObjectiveService = {
	Priority = 30,
	ObjectiveCompleted = Signal.new(),
	AllCompleted = Signal.new(),
	CoreDamaged = Signal.new(),
}

local TICK = 0.1

type Def = {
	Id: string,
	Name: string,
	Kind: string,
	Position: Vector3,
	Radius: number,
	Height: number?,
	Visual: BasePart?,
	SpawnsAfter: { [string]: { CFrame } }?,
}

local folder: Folder
local defs: { Def } = {}
local states: { Configuration } = {}
local rings: { BasePart } = {}
local activeIndex = 0
local attackers = "Pathogen"
local running = false
local accumulator = 0

local function setAttr(instance: Instance, name: string, value: any)
	if instance:GetAttribute(name) ~= value then
		instance:SetAttribute(name, value)
	end
end

local function makeRing(def: Def): BasePart
	local ring = Instance.new("Part")
	ring.Name = `ObjectiveRing_{def.Id}`
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.3, def.Radius * 2, def.Radius * 2)
	ring.CFrame = CFrame.new(def.Position) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.ForceField
	ring.Color = Color3.new(1, 1, 1)
	ring.Transparency = 0.2
	ring.Parent = workspace:FindFirstChild("Map") or workspace

	local beam = Instance.new("Part")
	beam.Name = "Beacon"
	beam.Size = Vector3.new(1.2, 120, 1.2)
	beam.CFrame = CFrame.new(def.Position + Vector3.new(0, 60, 0))
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Transparency = 0.6
	beam.Parent = ring
	return ring
end

local lastAttackersInZone: { Player } = {}

local function countInZone(def: Def): (number, number)
	local attack, defend = 0, 0
	table.clear(lastAttackersInZone)
	local height = def.Height or 24
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if humanoid and root and humanoid.Health > 0 then
			local offset = root.Position - def.Position
			local horizontal = Vector3.new(offset.X, 0, offset.Z).Magnitude
			if horizontal <= def.Radius and offset.Y >= -4 and offset.Y <= height then
				if player:GetAttribute("Team") == attackers then
					attack += 1
					table.insert(lastAttackersInZone, player)
				else
					defend += 1
				end
			end
		end
	end
	return attack, defend
end

local function explodeCore(def: Def)
	local visual = def.Visual
	local position = if visual then visual.Position else def.Position
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastRadius = 30
	explosion.BlastPressure = 0
	explosion.DestroyJointRadiusPercent = 0
	explosion.Parent = workspace
	if visual and visual.Parent then
		-- Shatter the visual into chunks.
		local color = visual.Color
		for _ = 1, 14 do
			local chunk = Instance.new("Part")
			chunk.Size = Vector3.one * math.random(2, 5)
			chunk.Color = color
			chunk.Material = Enum.Material.Neon
			chunk.CFrame = CFrame.new(position + Vector3.new(math.random(-6, 6), math.random(-6, 6), math.random(-6, 6)))
			chunk.CanQuery = false
			chunk.CanTouch = false
			chunk.AssemblyLinearVelocity = Vector3.new(math.random(-60, 60), math.random(30, 90), math.random(-60, 60))
			chunk.Parent = workspace
			Debris:AddItem(chunk, 6)
		end
		visual.Transparency = 1
		visual.CanCollide = false
		for _, child in visual:GetDescendants() do
			if child:IsA("Light") then
				child.Enabled = false
			end
		end
	end
end

local function complete(index: number)
	local def = defs[index]
	local state = states[index]
	setAttr(state, "Captured", true)
	setAttr(state, "Active", false)
	setAttr(state, "Progress", 1)
	local ring = rings[index]
	if ring then
		ring.Color = TeamConfig.Teams[attackers].Accent
		ring.Transparency = 0.6
	end
	if def.Kind == "Core" then
		explodeCore(def)
	end
	ObjectiveService.ObjectiveCompleted:Fire(index, def, table.clone(lastAttackersInZone))

	if index >= #defs then
		running = false
		ObjectiveService.AllCompleted:Fire()
	else
		activeIndex = index + 1
		setAttr(states[activeIndex], "Active", true)
	end
end

local function damageCore(amount: number)
	local def = defs[activeIndex]
	local state = states[activeIndex]
	if not running or not def or def.Kind ~= "Core" or not state then
		return
	end
	local maxHealth = state:GetAttribute("MaxHealth") :: number
	local health = math.max((state:GetAttribute("Health") :: number) - amount, 0)
	setAttr(state, "Health", math.floor(health))
	setAttr(state, "Progress", 1 - health / maxHealth)
	ObjectiveService.CoreDamaged:Fire(activeIndex, health, maxHealth)
	if health <= 0 then
		complete(activeIndex)
	end
end

local function tick(dt: number)
	local def = defs[activeIndex]
	local state = states[activeIndex]
	if not def or not state then
		return
	end
	local attack, defend = countInZone(def)
	setAttr(state, "Attackers", attack)
	setAttr(state, "Defenders", defend)
	local contested = attack > 0 and defend > 0
	setAttr(state, "Contested", contested)

	local ring = rings[activeIndex]
	if def.Kind == "Capture" then
		local progress = state:GetAttribute("Progress") :: number
		local rate = 1 / GameConfig.CaptureTime
		if attack > 0 and defend == 0 then
			local multiplier = math.min(1 + (attack - 1) * GameConfig.CaptureExtraPlayerBonus, GameConfig.CaptureMaxMultiplier)
			progress += rate * multiplier * dt
		elseif attack == 0 then
			progress -= rate * GameConfig.CaptureDecayRate * dt
		end
		progress = math.clamp(progress, 0, 1)
		setAttr(state, "Progress", math.floor(progress * 1000) / 1000)
		if ring then
			local defendColor = TeamConfig.Teams[TeamConfig.opposite(attackers :: any)].Accent
			local attackColor = TeamConfig.Teams[attackers].Accent
			ring.Color = if contested then Color3.fromRGB(255, 200, 40) else defendColor:Lerp(attackColor, progress)
		end
		if progress >= 1 then
			complete(activeIndex)
		end
	elseif def.Kind == "Core" then
		if attack > 0 and defend == 0 then
			damageCore(attack * GameConfig.CoreZoneDamagePerSecond * dt)
		end
		if ring then
			ring.Color = if contested then Color3.fromRGB(255, 200, 40) else TeamConfig.Teams[attackers].Accent
		end
	end
end

function ObjectiveService:DamageCore(player: Player, amount: number)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return
	end
	if player:GetAttribute("Team") ~= attackers then
		return
	end
	damageCore(math.min(amount, 500))
end

function ObjectiveService:GetActive(): (number?, Def?)
	if not running then
		return nil, nil
	end
	return activeIndex, defs[activeIndex]
end

function ObjectiveService:Stop()
	running = false
	folder:ClearAllChildren()
	for _, ring in rings do
		ring:Destroy()
	end
	table.clear(rings)
	table.clear(states)
	table.clear(defs)
	activeIndex = 0
end

function ObjectiveService:Begin(objectives: { any }, attackingTeam: string)
	self:Stop()
	attackers = attackingTeam
	for index, raw in objectives do
		local def = raw :: Def
		defs[index] = def
		local state = Instance.new("Configuration")
		state.Name = tostring(index)
		state:SetAttribute("Id", def.Id)
		state:SetAttribute("Name", def.Name)
		state:SetAttribute("Kind", def.Kind)
		state:SetAttribute("Order", index)
		state:SetAttribute("Position", def.Position)
		state:SetAttribute("Radius", def.Radius)
		state:SetAttribute("Progress", 0)
		state:SetAttribute("Contested", false)
		state:SetAttribute("Captured", false)
		state:SetAttribute("Active", index == 1)
		state:SetAttribute("Attackers", 0)
		state:SetAttribute("Defenders", 0)
		if def.Kind == "Core" then
			state:SetAttribute("Health", GameConfig.CoreHealth)
			state:SetAttribute("MaxHealth", GameConfig.CoreHealth)
			if def.Visual then
				def.Visual:SetAttribute("ObjectiveCore", true) -- weapons: hits on this part call DamageCore
			end
		end
		state.Parent = folder
		states[index] = state
		rings[index] = makeRing(def)
	end
	activeIndex = 1
	running = #defs > 0
end

function ObjectiveService:Init()
	local match = ReplicatedStorage:FindFirstChild("Match") or Instance.new("Folder")
	match.Name = "Match"
	match.Parent = ReplicatedStorage
	folder = Instance.new("Folder")
	folder.Name = "Objectives"
	folder.Parent = match
end

function ObjectiveService:Start()
	RunService.Heartbeat:Connect(function(dt)
		if not running then
			return
		end
		accumulator += dt
		if accumulator >= TICK then
			local elapsed = accumulator
			accumulator = 0
			tick(elapsed)
		end
	end)
end

return ObjectiveService
