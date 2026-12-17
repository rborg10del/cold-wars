# PROJECT STATE — running record

**Read this before every task. Update it in the same commit as any change.**
Last updated: 2026-12-17 (foundation thread)

## Implemented systems
| System | Status | Files |
|---|---|---|
| Bootstrap + lifecycle loader | Done | `src/server/Main.server.luau`, `src/client/Main.client.luau`, `src/shared/Util/Loader.luau` |
| Remote registry | Done | `src/shared/Net/Remotes.luau` |

## Script inventory
Type: S = Script, LS = LocalScript, MS = ModuleScript.

| Path (repo) | Studio path | Type | Purpose | Depends on |
|---|---|---|---|---|
| `src/server/Main.server.luau` | ServerScriptService.Server.Main | S | Loads all `*Service` modules | Loader |
| `src/client/Main.client.luau` | StarterPlayerScripts.Client.Main | LS | Loads all `*Controller` modules | Loader |
| `src/shared/Util/Loader.luau` | ReplicatedStorage.Shared.Util.Loader | MS | Init/Start lifecycle, `Loader.get(name)` | — |
| `src/shared/Net/Remotes.luau` | ReplicatedStorage.Shared.Net.Remotes | MS | Creates/fetches all remotes | — |

## Remotes (ReplicatedStorage.Remotes, created at runtime)
| Name | Kind | Direction | Payload | Validated by |
|---|---|---|---|---|
| StanceChanged | RemoteEvent | C→S | stance: string | (planned) MovementService |
| LeanUpdate | UnreliableRemoteEvent | C→S | lean: number | (planned) MovementService |
| LookUpdate | UnreliableRemoteEvent | C→S | pitch: number | (planned) MovementService |
| RequestTeam | RemoteFunction | C→S | team?: string | (planned) TeamService |
| MatchState | RemoteEvent | S→C | state table | — |
| Notify | RemoteEvent | S→C | kind, payload | — |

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
