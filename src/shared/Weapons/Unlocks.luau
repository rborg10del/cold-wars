--!strict
--[[
	Unlocks (ModuleScript, ReplicatedStorage.Shared.Weapons.Unlocks)
	Class unlock levels (player Level comes from the foundation's ProfileService, replicated
	as player attribute "Level"). Progression rewards play, never payment.
	Used by WeaponService (server check on RequestLoadout) and LoadoutMenuController (lock UI).
]]

local RunService = game:GetService("RunService")

local Unlocks = {
	-- Classes not listed are available from level 1.
	ClassLevels = {
		Immune = {
			Rifleman = 1,
			Neutrophil = 2,
			Macrophage = 3,
			Dendritic = 4,
			TCell = 5,
			Lymphocyte = 7,
			BCell = 9,
			Heavy = 12,
		},
		Pathogen = {
			Influenza = 1,
			Swarm = 2,
			Bacterium = 3,
			Corona = 5,
			Armored = 7,
			Toxic = 9,
			Spreader = 10,
			Mutant = 12,
		},
	} :: { [string]: { [string]: number } },

	-- Play-testing convenience: everything unlocked when running in Studio.
	UnlockAllInStudio = true,
}

function Unlocks.requiredLevel(faction: string, className: string): number
	local levels = Unlocks.ClassLevels[faction]
	return if levels and levels[className] then levels[className] else 1
end

function Unlocks.isUnlocked(player: Player, faction: string, className: string): boolean
	if Unlocks.UnlockAllInStudio and RunService:IsStudio() then
		return true
	end
	local level = player:GetAttribute("Level")
	return (if type(level) == "number" then level else 1) >= Unlocks.requiredLevel(faction, className)
end

return Unlocks
