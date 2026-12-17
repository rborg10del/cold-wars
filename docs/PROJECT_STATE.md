# PROJECT STATE — running record

**Read this before every task. Update it in the same commit as any change.**
Last updated: 2026-12-17 (foundation thread)

## Implemented systems
| System | Status | Files |
|---|---|---|
| Bootstrap + lifecycle loader | Done | `src/server/Main.server.luau`, `src/client/Main.client.luau`, `src/shared/Util/Loader.luau` |
| Remote registry | Done | `src/shared/Net/Remotes.luau` |
| Teams (Immune vs Pathogen, auto-balance, switch requests) | Done | `src/server/Services/TeamService.luau`, `src/shared/Config/TeamConfig.luau` |
| Character spawning, respawn, spawn protection | Done | `src/server/Services/CharacterService.luau` |
| Placeholder faction bodies (WBC blob / spiked virus) | Done | `src/server/Characters/CharacterVisuals.luau` |
| Map loading + spawn selection | Done | `src/server/Services/MapService.luau`, `src/server/Maps/*` |
| Proving Grounds test map (mantle walls, vault rails, slide ramp, crawl tunnels, cover) | Done | `src/server/Maps/ProvingGrounds.luau` |
| Server movement validation (stance, hip height, hitbox pose, lean/pitch replication, speed check) | Done | `src/server/Services/MovementService.luau` |
| Procedural pose layer (stance/lean/pitch on R15 joints) | Shared module done | `src/shared/Movement/CharacterPose.luau` |

## Script inventory
Type: S = Script, LS = LocalScript, MS = ModuleScript.

| Path (repo) | Studio path | Type | Purpose | Depends on |
|---|---|---|---|---|
| `src/server/Main.server.luau` | ServerScriptService.Server.Main | S | Loads all `*Service` modules | Loader |
| `src/client/Main.client.luau` | StarterPlayerScripts.Client.Main | LS | Loads all `*Controller` modules | Loader |
| `src/shared/Util/Loader.luau` | ReplicatedStorage.Shared.Util.Loader | MS | Init/Start lifecycle, `Loader.get(name)` | — |
| `src/shared/Net/Remotes.luau` | ReplicatedStorage.Shared.Net.Remotes | MS | Creates/fetches all remotes | — |
| `src/shared/Util/Signal.luau` | ReplicatedStorage.Shared.Util.Signal | MS | In-process events between systems | — |
| `src/shared/Util/Spring.luau` | ReplicatedStorage.Shared.Util.Spring | MS | Vector3 spring (camera kicks, sway) | — |
| `src/shared/Config/TeamConfig.luau` | ReplicatedStorage.Shared.Config.TeamConfig | MS | Faction names/colors, balance rule | — |
| `src/shared/Config/GameConfig.luau` | ReplicatedStorage.Shared.Config.GameConfig | MS | Respawn, spawn protection, round timings | — |
| `src/shared/Config/MovementConfig.luau` | ReplicatedStorage.Shared.Config.MovementConfig | MS | All movement tunables | — |
| `src/shared/Config/CameraConfig.luau` | ReplicatedStorage.Shared.Config.CameraConfig | MS | FOV, bob, tilt, landing kick | — |
| `src/shared/Movement/CharacterPose.luau` | ReplicatedStorage.Shared.Movement.CharacterPose | MS | Computes/writes R15 joint C0 offsets for stance, lean, pitch | — |
| `src/server/Services/TeamService.luau` | ServerScriptService.Server.Services.TeamService | MS (Service) | Teams, auto-balance, RequestTeam | TeamConfig, Remotes, Signal |
| `src/server/Services/MapService.luau` | ServerScriptService.Server.Services.MapService | MS (Service) | Builds maps into workspace.Map, lighting, spawn choice | Maps/*, Signal |
| `src/server/Services/CharacterService.luau` | ServerScriptService.Server.Services.CharacterService | MS (Service) | Spawn/respawn, attributes, spawn protection | TeamService, MapService, MovementService, CharacterVisuals, CharacterPose |
| `src/server/Services/MovementService.luau` | ServerScriptService.Server.Services.MovementService | MS (Service) | Stance validation, hip height, server pose, lean/pitch attrs, speed check | MovementConfig, CharacterPose, Remotes |
| `src/server/Characters/CharacterVisuals.luau` | ServerScriptService.Server.Characters.CharacterVisuals | MS (helper) | Builds placeholder faction bodies from parts | TeamConfig |
| `src/server/Maps/MapKit.luau` | ServerScriptService.Server.Maps.MapKit | MS (helper) | Part/wedge/tube/spawn helpers for code-built maps | — |
| `src/server/Maps/ProvingGrounds.luau` | ServerScriptService.Server.Maps.ProvingGrounds | MS (map) | Movement test course / default map | MapKit |

## Remotes (ReplicatedStorage.Remotes, created at runtime)
| Name | Kind | Direction | Payload | Validated by |
|---|---|---|---|---|
| StanceChanged | RemoteEvent | C→S, S→C | stance: string (S→C = correction) | MovementService (rate limit, slide speed) |
| LookUpdate | UnreliableRemoteEvent | C→S | pitch: number, lean: number | MovementService (clamp, quantize, throttle) |
| RequestTeam | RemoteFunction | C→S | team: string → (ok, team) | TeamService (balance, 1/s limit) |
| MatchState | RemoteEvent | S→C | state table | — |
| Notify | RemoteEvent | S→C | kind, payload | — |

## Replicated attributes (contract between systems)
| On | Attribute | Type | Set by | Meaning |
|---|---|---|---|---|
| Player | Team | string | TeamService | "Immune" or "Pathogen" |
| Character | Team | string | CharacterService | Faction of this body |
| Character | Stance | string | MovementService | Stand / Crouch / Prone / Slide |
| Character | Lean | number | MovementService | -1..1 |
| Character | LookPitch | number | MovementService | radians, + up |
| Character | SpawnProtected | bool | CharacterService | Combat must ignore damage while true |
| Humanoid | BaseHipHeight | number | CharacterService | HipHeight before stance offsets |
| Motor6D | BaseC0 | CFrame | CharacterPose.tagBase | Original joint C0 for the pose layer |

Character visuals: all parts under `Character.FactionBody` are CanQuery=false; raycast hits land on the real R15 parts (Head = headshot).

## Asset dependencies
No external assets yet. Everything visual is built from primitives in code.
Needed later (Risto to create/upload; never invent IDs):
- Animations: idle/walk/run/crouch/prone/slide/mantle/land, per-weapon hold/reload/inspect, hit react, death.
- Sounds: footsteps per surface, slide, land, every weapon fire/reload/impact, hit marker, kill confirm, UI.
- Meshes (optional upgrade): faction bodies, weapon models.

## Outstanding tasks
See `TASKS.md` (ordered). Current focus: Phase 1–2 (foundation thread), Phase 3 (weapons thread).

## Known issues / limitations
- None yet.
