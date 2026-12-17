# Meshes: generated organic models and how to import them

Blender couldn't be reached from the build environment, so the organic meshes are generated in
code by `tools/meshes/generate_meshes.py` (numpy + trimesh, no external assets). Each one is a
`.glb` in `assets/meshes/` with an embedded PBR material (base colour, normal, roughness), so
Studio's 3D Importer turns it into a MeshPart with a SurfaceAppearance.

| Template | Triangles | Used for (MeshConfig.Swaps) |
|---|---|---|
| `NasalHair` | 2.4k | NasalHair, Stubble, VellusHair, HairShaft, VestibuleHair, MoleHair (every hair tube in the maps) |
| `RedBloodCell` | 3.1k | backdrop blood cells (Nostril roof vessels, Lung capillaries) |
| `Cilium` | 1.2k | not swapped yet (map strands are Y-up blocks); `CiliumMesh` for future X-axis cilia |
| `Alveolus` | 9.5k | `Alveolus` parts (none yet; ready for the Lungs props) |
| `MucusBlob` | 3.1k | `MucusBlob` parts (none yet) |
| `SkinFlake` | 3.1k | `SkinFlakeMesh` parts (none yet) |
| `VirusCapsid`, `Leukocyte`, `Bacterium` | 11.4k / 6.6k / 3.2k | faction bodies: the weapons thread owns `CharacterVisuals`, wiring them there is its call |

Convention: long axis = +X, centred, like a Roblox cylinder. The code keeps building the same
Size/CFrame, so a mesh simply replaces the primitive.

## Import (once, in Studio)

1. **Home → Import 3D**, pick a `.glb` from `assets/meshes/`. Keep the defaults; make sure
   textures are imported (the preview shows the colours). Click **Import**.
2. In the Explorer, create `ReplicatedStorage → Assets → Meshes` (Folders; `Assets` may already
   exist for weapons).
3. Drag the imported **MeshPart** (inside the imported Model) into `Meshes` and rename it to the
   template name exactly (`NasalHair`, `RedBloodCell`, ...). Delete the empty Model.
4. On the MeshPart: `Anchored = true`, `CollisionFidelity = Hull`, `RenderFidelity = Automatic`.
5. Save the place. Rojo doesn't manage `ReplicatedStorage.Assets`, so syncing keeps it.

The next time a map loads, every part named in `MeshConfig.Swaps` is built from the mesh. Remove
the MeshPart to go back to primitives. Nothing else needs changing.

## Regenerate / tweak

`python3 tools/meshes/generate_meshes.py assets/meshes` (add `--pngs` for loose texture maps).
Shapes and colours are at the bottom of the script (`BUILDERS`, `STYLES`).
