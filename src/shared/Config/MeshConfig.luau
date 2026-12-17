--!strict
--[[
	MeshConfig (ModuleScript, ReplicatedStorage.Shared.Config.MeshConfig)

	Optional mesh upgrade for code-built geometry (Shared/World/MeshLibrary). When a
	MeshPart template exists at ReplicatedStorage.Assets.Meshes.<Template>, every part the
	maps / backdrops build with a listed name is made from that template instead of a
	primitive (same Size and CFrame; the mesh is stretched to fit). Without the template
	nothing changes, so this is safe to ship before the meshes are imported.

	Templates come from tools/meshes/generate_meshes.py (assets/meshes/*.glb); import steps in
	docs/MESHES.md. Convention: long axis = +X, like a Roblox cylinder.
]]

local MeshConfig = {}

MeshConfig.Folder = { "Assets", "Meshes" } -- under ReplicatedStorage

-- Part name (as the map / backdrop code names it) -> template name.
MeshConfig.Swaps = {
	-- Hairs (map tubes; cylinders along X)
	NasalHair = "NasalHair",
	Stubble = "NasalHair",
	VellusHair = "NasalHair",
	HairShaft = "NasalHair",
	VestibuleHair = "NasalHair",
	MoleHair = "NasalHair",
	-- Cilium template is generated too, but the map strands are Y-up blocks (Sway pivots
	-- on that), so it is not swapped yet; name a future X-axis cilium part "CiliumMesh".
	CiliumMesh = "Cilium",
	-- Blood
	RedBloodCell = "RedBloodCell",
	-- Mucus / sacs / flakes
	MucusBlob = "MucusBlob",
	Alveolus = "Alveolus",
	SkinFlakeMesh = "SkinFlake",
} :: { [string]: string }

return MeshConfig
