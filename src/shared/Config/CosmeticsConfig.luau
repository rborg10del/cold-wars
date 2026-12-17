--!strict
--[[
	CosmeticsConfig (ModuleScript, ReplicatedStorage.Shared.Config.CosmeticsConfig)

	"Strains": cosmetic variants of each faction body, unlocked by player level.
	Only the detail colors change (nucleus/spike tips and visor glow); the body
	color stays the faction color so teams remain instantly readable.
	Purely cosmetic: no gameplay effect.
]]

export type Strain = {
	Id: string,
	Name: string,
	Level: number,
	Secondary: Color3, -- Immune: nucleus · Pathogen: spike tips
	Accent: Color3, -- visor glow
}

local CosmeticsConfig = {}

CosmeticsConfig.Strains = {
	Immune = {
		{ Id = "Default", Name = "Neutrophil", Level = 1, Secondary = Color3.fromRGB(122, 86, 214), Accent = Color3.fromRGB(70, 180, 255) },
		{ Id = "Eosinophil", Name = "Eosinophil", Level = 5, Secondary = Color3.fromRGB(230, 90, 90), Accent = Color3.fromRGB(255, 160, 120) },
		{ Id = "Basophil", Name = "Basophil", Level = 10, Secondary = Color3.fromRGB(40, 50, 160), Accent = Color3.fromRGB(120, 140, 255) },
		{ Id = "Macrophage", Name = "Macrophage", Level = 20, Secondary = Color3.fromRGB(200, 160, 60), Accent = Color3.fromRGB(255, 220, 110) },
		{ Id = "KillerT", Name = "Killer T-Cell", Level = 35, Secondary = Color3.fromRGB(20, 20, 24), Accent = Color3.fromRGB(255, 50, 70) },
	},
	Pathogen = {
		{ Id = "Default", Name = "Influenza", Level = 1, Secondary = Color3.fromRGB(214, 48, 140), Accent = Color3.fromRGB(255, 70, 160) },
		{ Id = "Rhino", Name = "Rhinovirus", Level = 5, Secondary = Color3.fromRGB(255, 160, 30), Accent = Color3.fromRGB(255, 200, 60) },
		{ Id = "Corona", Name = "Coronavirus", Level = 10, Secondary = Color3.fromRGB(220, 30, 30), Accent = Color3.fromRGB(255, 90, 60) },
		{ Id = "Phage", Name = "Bacteriophage", Level = 20, Secondary = Color3.fromRGB(80, 220, 255), Accent = Color3.fromRGB(140, 255, 255) },
		{ Id = "Prion", Name = "Rogue Prion", Level = 35, Secondary = Color3.fromRGB(150, 0, 255), Accent = Color3.fromRGB(200, 120, 255) },
	},
} :: { [string]: { Strain } }

function CosmeticsConfig.find(team: string, id: string): Strain?
	local list = CosmeticsConfig.Strains[team]
	if not list then
		return nil
	end
	for _, strain in list do
		if strain.Id == id then
			return strain
		end
	end
	return nil
end

return CosmeticsConfig
