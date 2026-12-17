# CLAUDE.md — working rules for COLD WARS

Read `docs/PROJECT_STATE.md` **before every task** and update it **in the same commit** as any change to scripts, systems, assets, or remotes. Record design/technical calls in `docs/DECISIONS.md`. Take work from `TASKS.md` in order.

## Stack
- Roblox, Luau (`--!strict` where practical), Rojo 7 (`default.project.json`). Files: `*.server.luau` = Script, `*.client.luau` = LocalScript, `*.luau` = ModuleScript.
- Lint with `selene src`, format with `stylua src`.

## Tree mapping
| Repo path | Studio location |
|---|---|
| `src/shared` | `ReplicatedStorage.Shared` |
| `src/server` | `ServerScriptService.Server` |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` |

## Architecture rules
1. **Two bootstraps only**: `src/server/Main.server.luau` and `src/client/Main.client.luau`. Do not add other Scripts/LocalScripts.
2. **Systems are ModuleScripts** auto-loaded by `Shared/Util/Loader`: server modules named `*Service` anywhere under `src/server`, client modules named `*Controller` anywhere under `src/client`. Each returns a table with optional `Priority` (lower runs first, default 100), `Init()` (no yielding, no cross-calls), `Start()` (may yield). Get another system with `Loader.get("Name")`.
   Helper modules that must NOT auto-load simply avoid those suffixes.
3. **Remotes only via `Shared/Net/Remotes`**. Add the name to `Remotes.Names` (and to `Remotes.Kinds` if it is not a RemoteEvent). The server bootstrap creates all of them at startup; clients wait. On the client, fetch remotes in `Start`, not `Init` (it yields). Use `UnreliableRemoteEvent` for high-frequency cosmetic data (lean, look pitch).
4. **Server-authoritative**: the client sends *intent* (input, aim ray, stance request). The server validates (rate limits, cooldowns, distances, line of sight, state) and decides hits, damage, deaths, objective progress. Never trust a client-sent damage/hit/kill value.
5. **Tunables live in `src/shared/Config/*`**. No magic numbers for gameplay in systems.
6. **No fabricated asset IDs.** Placeholder visuals are built from Parts/MeshParts primitives in code. When a real asset is needed, list it under "Asset dependencies" in `docs/PROJECT_STATE.md`.
7. Clean up connections on character removal / player leaving. No per-frame RemoteEvent spam; throttle (≤ 20 Hz) and only send on change.
8. Avoid deprecated APIs (`wait`, `spawn`, `delay`, `BodyVelocity`, `Instance.new(x, parent)`). Use `task.*`, constraints, `workspace:Raycast`, `RaycastParams`.

9. **Studio MCP never edits Rojo-synced scripts.** Use it to playtest, read output, inspect and experiment; code changes go to `src/` (docs/STUDIO_MCP.md).

## Ownership (parallel work)
- Weapons/combat: `src/shared/Weapons`, `src/server/Combat`, `src/client/Weapons`.
- Everything else (movement, camera, teams, characters, rounds, maps, docs): foundation thread.
Don't edit another area's files without reason; if you must, note it in PROJECT_STATE.

## Git
Small commits straight to `main`. `git pull --rebase` before every push.
