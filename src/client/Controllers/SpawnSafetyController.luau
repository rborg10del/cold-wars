--!strict
--[[
	SpawnSafetyController (ModuleScript, StarterPlayerScripts.Client.Controllers.SpawnSafetyController)

	With StreamingEnabled the client simulates its own body. After a spawn or a server
	teleport the ground there may not have streamed in yet, so the body fell through the
	world and died (first Studio playtest). This holds the local root (locally anchored)
	after every placement until a downward ray finds ground within GameConfig.Rescue.GroundProbe
	studs, or HoldMaxTime passes. Placement = new character, or the server's "PlacedAt"
	character attribute changing (CharacterService:Place).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local SpawnSafetyController = { Priority = 15 }

local C = GameConfig.Rescue
local player = Players.LocalPlayer
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local token = 0

local function hold(character: Model)
	token += 1
	local mine = token
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end
	local started = os.clock()
	root.Anchored = true
	rayParams.FilterDescendantsInstances = { character }
	while mine == token and character.Parent and os.clock() - started < C.HoldMaxTime do
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -C.GroundProbe, 0), rayParams)
		if hit then
			break
		end
		RunService.Heartbeat:Wait()
	end
	if mine == token then
		root.Anchored = false
	end
end

local function watch(character: Model)
	task.spawn(hold, character)
	character:GetAttributeChangedSignal("PlacedAt"):Connect(function()
		task.spawn(hold, character)
	end)
end

function SpawnSafetyController:Init() end

function SpawnSafetyController:Start()
	if player.Character then
		watch(player.Character)
	end
	player.CharacterAdded:Connect(watch)
end

return SpawnSafetyController
