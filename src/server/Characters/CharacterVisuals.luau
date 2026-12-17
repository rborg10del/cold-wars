--!strict
--[[
	CharacterVisuals (ModuleScript, ServerScriptService.Server.Characters.CharacterVisuals)
	Not auto-loaded (no "Service" suffix). Used by CharacterService.

	Builds PLACEHOLDER faction bodies from primitive parts and welds them to an R15 rig.
	No external assets. Replace with real meshes later (see PROJECT_STATE asset list).

	Hit detection rule: every visual part here is CanQuery = false / CanCollide = false /
	Massless, so weapon raycasts only hit the real R15 parts (Head = headshot box).

	Immune (white blood cell / neutrophil): translucent white membrane blob with a
	purple multi-lobed nucleus, pseudopod bumps, a blue tactical visor and harness straps.
	Pathogen (virus): green capsid sphere covered in magenta-tipped spike proteins and a
	glowing slit visor.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TeamConfig = require(ReplicatedStorage.Shared.Config.TeamConfig)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)

local CharacterVisuals = {}

local BODY_PARTS_TO_HIDE = { "Head", "UpperTorso", "LowerTorso" }
local LIMBS = {
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

local function visualPart(props: { [string]: any }): BasePart
	local className = props.ClassName or "Part"
	local part = Instance.new(className) :: BasePart
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		if key ~= "ClassName" then
			(part :: any)[key] = value
		end
	end
	return part
end

local function attach(part: BasePart, to: BasePart, offset: CFrame, parent: Instance)
	part.CFrame = to.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = part
	weld.Parent = part
	part.Parent = parent
end

-- Evenly spread `count` unit vectors on a sphere.
local function fibonacciSphere(count: number): { Vector3 }
	local points = {}
	local golden = math.pi * (3 - math.sqrt(5))
	for i = 0, count - 1 do
		local y = 1 - (i / (count - 1)) * 2
		local radius = math.sqrt(1 - y * y)
		local theta = golden * i
		table.insert(points, Vector3.new(math.cos(theta) * radius, y, math.sin(theta) * radius))
	end
	return points
end

local function buildImmune(model: Model, torso: BasePart, def: TeamConfig.TeamDef)
	local center = CFrame.new(0, 0.9, 0)
	local radius = 2.3

	attach(
		visualPart({
			Name = "Membrane",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * radius * 2,
			Color = def.Primary,
			Material = Enum.Material.Glass,
			Transparency = 0.35,
		}),
		torso,
		center,
		model
	)

	-- Multi-lobed nucleus (neutrophil signature), visible through the membrane.
	local lobes = {
		CFrame.new(-0.7, 0.3, 0.2),
		CFrame.new(0.1, 0.65, 0.35),
		CFrame.new(0.75, 0.1, 0.1),
		CFrame.new(0, -0.45, 0.4),
	}
	for i, lobe in lobes do
		attach(
			visualPart({
				Name = `NucleusLobe{i}`,
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * (1.05 + (i % 2) * 0.2),
				Color = def.Secondary,
				Material = Enum.Material.SmoothPlastic,
			}),
			torso,
			center * lobe,
			model
		)
	end

	-- Pseudopod bumps give an irregular, organic silhouette.
	for i, dir in fibonacciSphere(9) do
		if dir.Z < 0.5 then -- keep the face side clean
			attach(
				visualPart({
					Name = `Pseudopod{i}`,
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * (0.9 + (i % 3) * 0.25),
					Color = def.Primary,
					Material = Enum.Material.SmoothPlastic,
					Transparency = 0.15,
				}),
				torso,
				center * CFrame.new(dir * (radius - 0.15)),
				model
			)
		end
	end

	-- Tactical visor (faces -Z, the character's forward).
	attach(
		visualPart({
			Name = "Visor",
			Size = Vector3.new(2.2, 0.55, 0.4),
			Color = def.Accent,
			Material = Enum.Material.Neon,
			Transparency = 0.1,
		}),
		torso,
		center * CFrame.new(0, 0.55, -radius + 0.25),
		model
	)

	-- Harness straps (military gear read).
	for _, angle in { -0.5, 0.5 } do
		attach(
			visualPart({
				Name = "Strap",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.35, radius * 2.02, radius * 2.02),
				Color = Color3.fromRGB(52, 62, 78),
				Material = Enum.Material.Fabric,
			}),
			torso,
			center * CFrame.Angles(0, 0, math.pi / 2) * CFrame.Angles(angle, 0, 0),
			model
		)
	end
end

local function buildPathogen(model: Model, torso: BasePart, def: TeamConfig.TeamDef)
	local center = CFrame.new(0, 0.9, 0)
	local radius = 1.95

	attach(
		visualPart({
			Name = "Capsid",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * radius * 2,
			Color = def.Primary,
			Material = Enum.Material.Slate,
		}),
		torso,
		center,
		model
	)

	-- Spike proteins: stalk + bulb, spread evenly over the capsid.
	for i, dir in fibonacciSphere(16) do
		if dir.Z > -0.75 then -- leave the visor area open
			local up = if math.abs(dir.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
			local look = CFrame.lookAt(Vector3.zero, dir, up)
			local stalkLength = 1.1
			attach(
				visualPart({
					Name = `Spike{i}`,
					Size = Vector3.new(0.25, 0.25, stalkLength),
					Color = def.Primary:Lerp(Color3.new(0, 0, 0), 0.3),
					Material = Enum.Material.SmoothPlastic,
				}),
				torso,
				center * look * CFrame.new(0, 0, -(radius + stalkLength / 2 - 0.1)),
				model
			)
			attach(
				visualPart({
					Name = `SpikeTip{i}`,
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * 0.6,
					Color = def.Secondary,
					Material = Enum.Material.Neon,
				}),
				torso,
				center * look * CFrame.new(0, 0, -(radius + stalkLength)),
				model
			)
		end
	end

	attach(
		visualPart({
			Name = "Visor",
			Size = Vector3.new(1.9, 0.3, 0.35),
			Color = def.Accent,
			Material = Enum.Material.Neon,
		}),
		torso,
		center * CFrame.new(0, 0.45, -radius + 0.12),
		model
	)
end

function CharacterVisuals.apply(character: Model, team: string, strainId: string?)
	local baseDef = TeamConfig.Teams[team]
	if not baseDef then
		return
	end
	-- Cosmetic strain overrides only the detail colors.
	local def = table.clone(baseDef)
	local strain = CosmeticsConfig.find(team, strainId or "Default")
	if strain then
		def.Secondary = strain.Secondary
		def.Accent = strain.Accent
	end
	local torso = character:FindFirstChild("UpperTorso") :: BasePart?
	if not torso then
		warn("[CharacterVisuals] character has no UpperTorso (R15 required)")
		return
	end

	-- Strip avatar items so silhouettes stay readable.
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") or child:IsA("Clothing") or child:IsA("ShirtGraphic") then
			child:Destroy()
		end
	end

	for _, name in BODY_PARTS_TO_HIDE do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Transparency = 1
			for _, decal in part:GetChildren() do
				if decal:IsA("Decal") then
					decal:Destroy()
				end
			end
		end
	end

	local limbColor = if team == "Immune"
		then Color3.fromRGB(150, 164, 186)
		else def.Primary:Lerp(Color3.new(0, 0, 0), 0.35)
	for _, name in LIMBS do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Color = limbColor
			part.Material = Enum.Material.SmoothPlastic
		end
	end

	local model = Instance.new("Model")
	model.Name = "FactionBody"
	model.Parent = character

	if team == "Immune" then
		buildImmune(model, torso, def)
	else
		buildPathogen(model, torso, def)
	end
end

return CharacterVisuals
