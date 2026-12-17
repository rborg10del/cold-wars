--!strict
--[[
	TrainingDummyService (ModuleScript, ServerScriptService.Server.Combat.TrainingDummyService)
	Auto-loaded. Studio-only test targets (CombatConfig.TrainingDummies.Enabled = "Studio").
	Spawns a row of R15 dummies in workspace.CombatNPCs in front of the Immune spawn:
	  * "Dummy (static)"         stands still: check damage numbers, headshots, falloff
	  * "Dummy (strafing)"       walks side to side: check lag compensation / tracers
	  * "Dummy (bacteria)"       PathogenType = "Bacteria": check the Antibiotic Launcher bonus
	Team attribute "Dummy" so both factions can damage them. They respawn after death.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Loader = require(ReplicatedStorage.Shared.Util.Loader)
local CombatConfig = require(ReplicatedStorage.Shared.Weapons.CombatConfig)
local CombatUtil = require(script.Parent.CombatUtil)

local TrainingDummyService = { Priority = 200 }

type DummySpec = { name: string, offset: Vector3, strafe: boolean, tags: { [string]: any }? }

local SPECS: { DummySpec } = {
	{ name = "Dummy (static)", offset = Vector3.new(-12, 0, -40), strafe = false },
	{ name = "Dummy (strafing)", offset = Vector3.new(0, 0, -55), strafe = true },
	{
		name = "Dummy (bacteria)",
		offset = Vector3.new(12, 0, -40),
		strafe = false,
		tags = { PathogenType = "Bacteria" },
	},
	{ name = "Dummy (far)", offset = Vector3.new(0, 0, -160), strafe = false },
}

local function enabled(): boolean
	local setting = CombatConfig.TrainingDummies.Enabled
	if setting == "Studio" then
		return RunService:IsStudio()
	end
	return setting == true
end

local function spawnDummy(spec: DummySpec, base: CFrame)
	local description = Instance.new("HumanoidDescription")
	local model = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	model.Name = spec.name
	model:SetAttribute("Team", "Dummy")
	model:SetAttribute("DisplayName", spec.name)
	if spec.tags then
		for k, v in spec.tags do
			model:SetAttribute(k, v)
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayName = spec.name
	humanoid.MaxHealth = CombatConfig.MaxHealth
	humanoid.Health = CombatConfig.MaxHealth
	humanoid.BreakJointsOnDeath = false
	humanoid.WalkSpeed = 14
	local spawnCf = base * CFrame.new(spec.offset) * CFrame.Angles(0, math.pi, 0)
	model:PivotTo(spawnCf + Vector3.new(0, 4, 0))
	model.Parent = CombatUtil.folder("CombatNPCs")

	local alive = true
	if spec.strafe then
		task.spawn(function()
			local side = 1
			while alive and model.Parent do
				humanoid:MoveTo((spawnCf * CFrame.new(side * 14, 0, 0)).Position)
				side = -side
				task.wait(2.2)
			end
		end)
	end
	humanoid.Died:Once(function()
		alive = false
		task.wait(CombatConfig.TrainingDummies.RespawnTime)
		model:Destroy()
		spawnDummy(spec, base)
	end)
end

function TrainingDummyService:Start()
	if not enabled() then
		return
	end
	task.wait(2) -- let MapService build the map and spawns
	local ok, MapService = pcall(Loader.get, "MapService")
	local base = CFrame.new(0, 5, 0)
	if ok and MapService then
		local okSpawn, cf = pcall(MapService.GetSpawnCFrame, MapService, "Immune")
		if okSpawn and typeof(cf) == "CFrame" then
			base = cf
		end
	end
	for _, spec in SPECS do
		spawnDummy(spec, base)
	end
end

return TrainingDummyService
