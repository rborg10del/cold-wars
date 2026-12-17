--!strict
--[[
	Zones (ModuleScript, ServerScriptService.Server.Match.Zones)
	Not auto-loaded. Who is standing inside a cylindrical zone: living players
	AND combat bots (workspace.CombatNPCs models with a "Team" attribute), so
	objectives, control points and Survival work with bots too.
]]

local Players = game:GetService("Players")

local Zones = {}

export type Occupants = {
	Immune: number,
	Pathogen: number,
	ImmunePlayers: { Player },
	PathogenPlayers: { Player },
}

local function inside(position: Vector3, center: Vector3, radius: number, height: number): boolean
	local offset = position - center
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= radius and offset.Y >= -4 and offset.Y <= height
end

function Zones.occupants(center: Vector3, radius: number, height: number?): Occupants
	local h = height or 24
	local result: Occupants = { Immune = 0, Pathogen = 0, ImmunePlayers = {}, PathogenPlayers = {} }

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if humanoid and root and humanoid.Health > 0 and inside(root.Position, center, radius, h) then
			local team = player:GetAttribute("Team")
			if team == "Immune" then
				result.Immune += 1
				table.insert(result.ImmunePlayers, player)
			elseif team == "Pathogen" then
				result.Pathogen += 1
				table.insert(result.PathogenPlayers, player)
			end
		end
	end

	local npcs = workspace:FindFirstChild("CombatNPCs")
	if npcs then
		for _, model in npcs:GetChildren() do
			if model:IsA("Model") and model:GetAttribute("IsBot") then
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
				if humanoid and root and humanoid.Health > 0 and inside(root.Position, center, radius, h) then
					local team = model:GetAttribute("Team")
					if team == "Immune" then
						result.Immune += 1
					elseif team == "Pathogen" then
						result.Pathogen += 1
					end
				end
			end
		end
	end
	return result
end

-- Bots (if the combat bot system exists) head for a position.
function Zones.setBotGoal(team: string, position: Vector3?)
	local Loader = require(game:GetService("ReplicatedStorage").Shared.Util.Loader)
	local ok, bots = pcall(Loader.get, "BotService")
	if ok and bots and bots.SetGoal then
		pcall(bots.SetGoal, bots, team, position)
	end
end

return Zones
