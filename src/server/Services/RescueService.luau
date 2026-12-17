--!strict
--[[
	RescueService (ModuleScript, ServerScriptService.Server.Services.RescueService)

	Safety net after the first Studio playtest (players fell between skin tiles and got
	stuck; others fell out of the world on spawn). Every GameConfig.Rescue.CheckInterval:
	- a body below the map's KillY (map data `KillY`, else GameConfig.Rescue.KillY) is put
	  back on its team spawn instead of dying in the void;
	- a body whose torso has been inside solid terrain for StuckChecks checks in a row is
	  lifted onto the surface above it (or its spawn if there is none).
	Moves go through CharacterService:Place (streams the destination first).
	Depends on CharacterService, MapService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local Loader = require(Shared.Util.Loader)

local RescueService = { Priority = 70 }

local C = GameConfig.Rescue
local stuckCount: { [Player]: number } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

-- True when the voxel at `position` is mostly solid (not air or water).
local function insideTerrain(position: Vector3): boolean
	local terrain = workspace.Terrain
	local lo = position - Vector3.new(2, 2, 2)
	local region = Region3.new(lo, lo + Vector3.new(4, 4, 4)):ExpandToGrid(4)
	local ok, materials, occupancies = pcall(function()
		return terrain:ReadVoxels(region, 4)
	end)
	if not ok or not materials or not materials[1] or not materials[1][1] then
		return false
	end
	local material = materials[1][1][1]
	return material ~= Enum.Material.Air and material ~= Enum.Material.Water and occupancies[1][1][1] > 0.9
end

local function spawnFor(player: Player): CFrame
	local team = (player:GetAttribute("Team") or "") :: string
	return Loader.get("MapService"):GetSpawnCFrame(team) + Vector3.new(0, 4, 0)
end

local function check()
	local mapService = Loader.get("MapService")
	local characterService = Loader.get("CharacterService")
	local _, data = mapService:GetCurrent()
	local killY = if data and type(data.KillY) == "number" then data.KillY else C.KillY
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and root and humanoid and humanoid.Health > 0 then
			local position = root.Position
			if position.Y < killY then
				stuckCount[player] = 0
				characterService:Place(player, spawnFor(player))
			elseif insideTerrain(position) then
				local count = (stuckCount[player] or 0) + 1
				stuckCount[player] = count
				if count >= C.StuckChecks then
					stuckCount[player] = 0
					rayParams.FilterDescendantsInstances = { character }
					local from = position + Vector3.new(0, 200, 0)
					local hit = workspace:Raycast(from, Vector3.new(0, -200, 0), rayParams)
					local target = if hit and not insideTerrain(hit.Position + Vector3.new(0, 4, 0))
						then CFrame.new(hit.Position + Vector3.new(0, 5, 0)) * root.CFrame.Rotation
						else spawnFor(player)
					characterService:Place(player, target)
				end
			else
				stuckCount[player] = 0
			end
		end
	end
end

function RescueService:Init() end

function RescueService:Start()
	Players.PlayerRemoving:Connect(function(player)
		stuckCount[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(C.CheckInterval)
			local ok, err = pcall(check)
			if not ok then
				warn(`[RescueService] {err}`)
			end
		end
	end)
end

return RescueService
