--!strict
--[[
	Medals (ModuleScript, ReplicatedStorage.Shared.Weapons.Medals)
	Kill medals (weapons thread). Combat/MedalService awards them from DamageService
	kill credits and sends CombatFeedback("medal", { id, name, xp }); the HUD shows a
	toast. XP goes through ProfileService:AddXp. Bots and decoys never earn medals;
	dummies never count (DamageService does not credit them).
]]

export type Medal = { Id: string, Name: string, Xp: number, Color: Color3 }

local Medals = {}

Medals.MultiKillWindow = 4 -- seconds between kills to chain a multi-kill
Medals.LongShotDistance = 120 -- studs
Medals.ShutdownStreak = 5 -- victim streak that counts as a shutdown

local gold = Color3.fromRGB(255, 210, 80)
local red = Color3.fromRGB(255, 90, 90)
local blue = Color3.fromRGB(120, 210, 255)

Medals.ById = {
	Double = { Id = "Double", Name = "DOUBLE ELIMINATION", Xp = 50, Color = gold },
	Triple = { Id = "Triple", Name = "TRIPLE ELIMINATION", Xp = 100, Color = gold },
	Outbreak = { Id = "Outbreak", Name = "OUTBREAK (4+ CHAIN)", Xp = 200, Color = red },
	Streak5 = { Id = "Streak5", Name = "5 STREAK · SPREADING", Xp = 100, Color = red },
	Streak10 = { Id = "Streak10", Name = "10 STREAK · EPIDEMIC", Xp = 250, Color = red },
	Streak15 = { Id = "Streak15", Name = "15 STREAK · PANDEMIC", Xp = 400, Color = red },
	Revenge = { Id = "Revenge", Name = "REVENGE", Xp = 50, Color = blue },
	Shutdown = { Id = "Shutdown", Name = "SHUTDOWN", Xp = 100, Color = blue },
	LongShot = { Id = "LongShot", Name = "LONG SHOT", Xp = 50, Color = blue },
	Backstab = { Id = "Backstab", Name = "BACKSTAB", Xp = 50, Color = blue },
	FirstBlood = { Id = "FirstBlood", Name = "FIRST INFECTION", Xp = 75, Color = gold },
} :: { [string]: Medal }

-- Multi-kill medal for a chain length (1 = none).
function Medals.forChain(chain: number): string?
	if chain >= 4 then
		return "Outbreak"
	elseif chain == 3 then
		return "Triple"
	elseif chain == 2 then
		return "Double"
	end
	return nil
end

-- Streak medal exactly at these streak counts.
Medals.StreakAt = { [5] = "Streak5", [10] = "Streak10", [15] = "Streak15" } :: { [number]: string }

return Medals
