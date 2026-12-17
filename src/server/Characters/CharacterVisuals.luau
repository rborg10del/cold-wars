--!strict
--[[
	CharacterVisuals (ModuleScript, ServerScriptService.Server.Characters.CharacterVisuals)
	Not auto-loaded (no "Service" suffix). Used by CharacterService.

	Builds PLACEHOLDER faction bodies from primitive parts and welds them to an R15 rig.
	No external assets. Replace with real meshes later (see PROJECT_STATE asset list).

	Hit detection rule: every visual part here is CanQuery = false / CanCollide = false /
	Massless, so weapon raycasts only hit the real R15 parts (Head = headshot box).

	Owned by the weapons thread since 2026-12-17. One body per class (16 silhouettes):
	see ImmuneBodies / PathogenBodies. apply() is idempotent (rebuilds FactionBody), so
	WeaponService calls it again after a mid-life class change.
	apply(character, team, strainId?, className?) -- className defaults to the player's
	(or the model's) "Class" attribute. Sets character attribute BodyClass.
	Animated flagella use Motor6Ds tagged CW_Wiggle (client BodyMotionController).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TeamConfig = require(ReplicatedStorage.Shared.Config.TeamConfig)
local CosmeticsConfig = require(ReplicatedStorage.Shared.Config.CosmeticsConfig)
local BodyKit = require(script.Parent.BodyKit)
local ImmuneBodies = require(script.Parent.ImmuneBodies)
local PathogenBodies = require(script.Parent.PathogenBodies)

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

function CharacterVisuals.apply(character: Model, team: string, strainId: string?, className: string?)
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

	-- idempotent: a class change rebuilds the body
	local old = character:FindFirstChild("FactionBody")
	if old then
		old:Destroy()
	end
	local player = Players:GetPlayerFromCharacter(character)
	if not className then
		local fromAttr = if player then player:GetAttribute("Class") else character:GetAttribute("Class")
		className = if type(fromAttr) == "string" then fromAttr else nil
	end
	character:SetAttribute("BodyClass", className)

	local model = Instance.new("Model")
	model.Name = "FactionBody"
	local kit = BodyKit.new(model, torso, CFrame.new(0, 0.9, 0))
	local palette = { Primary = def.Primary, Secondary = def.Secondary, Accent = def.Accent }
	if team == "Immune" then
		ImmuneBodies.build(kit, palette, className)
	else
		PathogenBodies.build(kit, palette, className)
	end
	model.Parent = character
end

return CharacterVisuals
