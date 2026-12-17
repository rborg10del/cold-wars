--!strict
--[[
	MeshLibrary (ModuleScript, ReplicatedStorage.Shared.World.MeshLibrary)
	Not auto-loaded. Swaps named primitives for imported MeshParts (MeshConfig.Swaps).

	MeshLibrary.make(name, fallbackClass): BasePart
		A clone of the template for `name` if one was imported, else Instance.new(fallbackClass).
	MeshLibrary.hasLook(part): boolean
		True when the part carries its own SurfaceAppearance (callers then skip Color/Material).
	Shared by server maps (MapKit) and client backdrops.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshConfig = require(script.Parent.Parent.Config.MeshConfig)

local MeshLibrary = {}

local function folder(): Instance?
	local node: Instance? = ReplicatedStorage
	for _, name in MeshConfig.Folder do
		node = node and node:FindFirstChild(name)
	end
	return node
end

function MeshLibrary.template(name: string?): MeshPart?
	if not name then
		return nil
	end
	local templateName = MeshConfig.Swaps[name]
	if not templateName then
		return nil
	end
	local f = folder()
	local t = f and f:FindFirstChild(templateName)
	return if t and t:IsA("MeshPart") then t else nil
end

function MeshLibrary.make(name: string?, fallbackClass: string): BasePart
	local template = MeshLibrary.template(name)
	if template then
		return template:Clone()
	end
	return Instance.new(fallbackClass) :: BasePart
end

function MeshLibrary.hasLook(part: BasePart): boolean
	return part:FindFirstChildOfClass("SurfaceAppearance") ~= nil
end

return MeshLibrary
