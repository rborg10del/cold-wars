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
| Proving Grounds test map (mantle walls, vault rails, slide ramp, crawl tunnels, cover) | Done | `src/client/Controllers/CameraController.luau` | StarterPlayerScripts.Client.Controllers.CameraController | MS (Controller) | Custom first-person camera + effects + public recoil/FOV/sensitivity API | CameraConfig, MovementConfig, Spring |
| `src/client/Controllers/MovementController.luau` | StarterPlayerScripts.Client.Controllers.MovementController | MS (Controller) | Client movement simulation, stance input, mantle/vault, lean, sends StanceChanged/LookUpdate | MovementConfig, Remotes, CameraController, PlayerModule ControlModule |
| `src/client/Controllers/AnimationController.luau` | StarterPlayerScripts.Client.Controllers.AnimationController | MS (Controller) | Plays/blends locomotion + action animation slots | AnimationConfig, MovementController |
| `src/shared/Config/AnimationConfig.luau` | ReplicatedStorage.Shared.Config.AnimationConfig | MS | Animation slot ids (empty), reference speeds | — |
| `src/client/Controllers/EnvironmentController.luau` | StarterPlayerScripts.Client.Controllers.EnvironmentController | MS (Controller) | Animates tagged map parts locally (Sway/Pulse/Flow) | CollectionService |
| `src/server/Services/DominationService.luau` | ServerScriptService.Server.Services.DominationService | MS (Service) | Control points (-1..1 progress, owner), team score ticking | GameConfig, TeamConfig |
| `src/server/Services/SurvivalService.luau` | ServerScriptService.Server.Services.SurvivalService | MS (Service) | Bot waves, host vitality | BotService (weapons), MapService, Zones |
| `src/server/Match/Zones.luau` | ServerScriptService.Server.Match.Zones | MS (helper) | Zone occupancy (players + bots), bot goal helper | BotService (optional) |
| `src/server/Services/ProfileService.luau` | ServerScriptService.Server.Services.ProfileService | MS (Service) | DataStore profiles, XP/levels, stat tracking | ProgressionConfig, DamageService (optional), ObjectiveService, MatchService |
| `src/shared/Config/CosmeticsConfig.luau` | ReplicatedStorage.Shared.Config.CosmeticsConfig | MS | Strain definitions + unlock levels | — |
| `src/shared/Config/ProgressionConfig.luau` | ReplicatedStorage.Shared.Config.ProgressionConfig | MS | XP rewards, level curve, DataStore name | — |
| `src/server/Maps/BrainStage.luau` | ServerScriptService.Server.Maps.BrainStage | MS (map) | Stage 3 (final) map | MapKit |
| `src/server/Maps/NoseStage.luau` | ServerScriptService.Server.Maps.NoseStage | MS (map) | Stage 2 map | MapKit |
| `src/client/Controllers/CinematicController.luau` | StarterPlayerScripts.Client.Controllers.CinematicController | MS (Controller) | Local-only defeat cutscene | Remotes (Notify), CameraController |
| `src/client/Controllers/ScoreboardController.luau` | StarterPlayerScripts.Client.Controllers.ScoreboardController | MS (Controller) | Builds PlayerGui.Scoreboard; reads Kills/Deaths/Assists + Match attrs | TeamConfig, Remotes, CinematicController |
| `src/client/Controllers/HudController.luau` | StarterPlayerScripts.Client.Controllers.HudController | MS (Controller) | Builds PlayerGui.MatchHud, reads Match attributes, Notify banners, team menu | TeamConfig, Remotes, CameraController |
| `src/client/Controllers/CharacterPoseController.luau` | StarterPlayerScripts.Client.Controllers.CharacterPoseController | MS (Controller) | Smooth third-person poses for every character | CharacterPose, MovementController, CameraController |
| `src/server/Services/MatchService.luau` | ServerScriptService.Server.Services.MatchService | MS (Service) | Match/stage state machine, timers, scores, Notify events | MapService, TeamService, CharacterService, ObjectiveService, DamageService (optional) |
| `src/server/Services/ObjectiveService.luau` | ServerScriptService.Server.Services.ObjectiveService | MS (Service) | Capture zones + core health, rings/beacons, replicated objective attributes | GameConfig, TeamConfig |
| `src/server/Maps/SkinStage.luau` | ServerScriptService.Server.Maps.SkinStage | MS (map) | Stage 1 map, spawns, objectives, lighting | MapKit |
| `src/server/Maps/ProvingGrounds.luau` |
| Server movement validation (stance, hip height, hitbox pose, lean/pitch replication, speed check) | Done | `src/server/Services/MovementService.luau` |
| Procedural pose layer (stance/lean/pitch on R15 joints) | Done (server snap + client blend) | `src/shared/Movement/CharacterPose.luau`, `src/client/Controllers/CharacterPoseController.luau` |
| Hybrid camera: scriptable first-person (bob, strafe tilt, landing spring, lean offset/roll, slide roll, sprint/slide FOV), death cam, debug third-person (V), recoil/FOV/sensitivity API | Done | `src/client/Controllers/CameraController.luau` |
| Match state machine: Lobby → Stage intro → Stage (timer, objectives) → transition → … → End; replicated via ReplicatedStorage.Match attributes | Done | `src/server/Services/MatchService.luau` |
| Objectives: ordered capture zones + destructible cores, forward spawns, bonus time | Done | `src/server/Services/ObjectiveService.luau` |
| Stage 1 "The Skin" map (400×940 studs: skin plates, pore tunnel, giant hairs, fallen-hair bridge, capillary ridges, sweat gland, membrane node core) | Done | `src/server/Maps/SkinStage.luau` |
| Stage 2 "The Nose" map (280×880 cavern: nasal hair forest, turbinate shelves, airflow flank tunnel, mucus barriers + slowing puddles, cilia fields, gland capture, olfactory gateway core) | Done | `src/server/Services/DominationService.luau` | ServerScriptService.Server.Services.DominationService | MS (Service) | Control points (-1..1 progress, owner), team score ticking | GameConfig, TeamConfig |
| `src/server/Services/SurvivalService.luau` | ServerScriptService.Server.Services.SurvivalService | MS (Service) | Bot waves, host vitality | BotService (weapons), MapService, Zones |
| `src/server/Match/Zones.luau` | ServerScriptService.Server.Match.Zones | MS (helper) | Zone occupancy (players + bots), bot goal helper | BotService (optional) |
| `src/server/Services/ProfileService.luau` | ServerScriptService.Server.Services.ProfileService | MS (Service) | DataStore profiles, XP/levels, stat tracking | ProgressionConfig, DamageService (optional), ObjectiveService, MatchService |
| `src/shared/Config/CosmeticsConfig.luau` | ReplicatedStorage.Shared.Config.CosmeticsConfig | MS | Strain definitions + unlock levels | — |
| `src/shared/Config/ProgressionConfig.luau` | ReplicatedStorage.Shared.Config.ProgressionConfig | MS | XP rewards, level curve, DataStore name | — |
| `src/server/Maps/BrainStage.luau` | ServerScriptService.Server.Maps.BrainStage | MS (map) | Stage 3 (final) map | MapKit |
| `src/server/Maps/NoseStage.luau` |
| Stage 3 "The Brain" map (360×900: gyri lane ridges, glial towers + walkable myelinated axon bridges with racing impulses, neurons with dendrite trees, blood vessels with flowing RBCs, synaptic cleft capture, Neural Core) | Done | `src/server/Services/DominationService.luau` | ServerScriptService.Server.Services.DominationService | MS (Service) | Control points (-1..1 progress, owner), team score ticking | GameConfig, TeamConfig |
| `src/server/Services/SurvivalService.luau` | ServerScriptService.Server.Services.SurvivalService | MS (Service) | Bot waves, host vitality | BotService (weapons), MapService, Zones |
| `src/server/Match/Zones.luau` | ServerScriptService.Server.Match.Zones | MS (helper) | Zone occupancy (players + bots), bot goal helper | BotService (optional) |
| `src/server/Services/ProfileService.luau` | ServerScriptService.Server.Services.ProfileService | MS (Service) | DataStore profiles, XP/levels, stat tracking | ProgressionConfig, DamageService (optional), ObjectiveService, MatchService |
| `src/shared/Config/CosmeticsConfig.luau` | ReplicatedStorage.Shared.Config.CosmeticsConfig | MS | Strain definitions + unlock levels | — |
| `src/shared/Config/ProgressionConfig.luau` | ReplicatedStorage.Shared.Config.ProgressionConfig | MS | XP rewards, level curve, DataStore name | — |
| `src/server/Maps/BrainStage.luau` |
| Weapon hold/aim arm pose layer (reads EquippedWeapon / Aiming attributes) | Done | CharacterPose, CharacterPoseController, MovementService |
| Host-defeat cinematic (giant classic human, vitals monitor, X eyes, physics ragdoll, letterbox), plays when Pathogens win the final stage | Done | `src/client/Controllers/CinematicController.luau` (+ CameraController:SetCinematic, MatchEnd payload `Cinematic`) |
| Scoreboard (hold Tab) + automatic match-end screen with MVP; default PlayerList disabled | Done | `src/client/Controllers/ScoreboardController.luau` |
| Player profiles (DataStore): XP, level, lifetime stats; XP for kills/assists/objectives/stage/match; XP toast | Done | `src/server/Services/ProfileService.luau`, `src/shared/Config/ProgressionConfig.luau`, HudController |
| Ammo resupply stations in every map (weapons ResupplyService hook) | Done | `MapKit.resupply` |
| Game modes rotating per match: Invasion (3 stages), Domination (3 control points, score race), Elimination (kill race) on a random stage map | Done | MatchService, `src/server/Services/DominationService.luau`, map `ArenaSpawns` / `ControlPoints`, HUD |
| Cosmetic strains (level-unlocked detail colors per faction, saved in profile, picker in M menu) | Done | `src/shared/Config/CosmeticsConfig.luau`, ProfileService, CharacterVisuals, HudController |
| Survival mode: all players Immune vs waves of Pathogen bots marching on the map's core; host vitality drains; cinematic on loss | Done | `src/server/Services/SurvivalService.luau`, MatchService, TeamService.ForcedTeam, HUD |
| Zones helper: players + combat bots counted in objective/control/survival zones; bots get goals from objectives | Done | `src/server/Match/Zones.luau` |
| Environmental animation (CollectionService tags Sway / Pulse / Flow, client-only) | Done | `src/client/Controllers/EnvironmentController.luau` |
| Surface speed multipliers (floor part attribute `SpeedMultiplier`, e.g. mucus 0.6) | Done | MovementController |
| Match HUD: stage title, timer, team kill counts, objective pills + progress, status line, center banners, objective world markers, lobby team menu (M); faction-themed | Done | `src/client/Controllers/EnvironmentController.luau` | StarterPlayerScripts.Client.Controllers.EnvironmentController | MS (Controller) | Animates tagged map parts locally (Sway/Pulse/Flow) | CollectionService |
| `src/server/Services/DominationService.luau` | ServerScriptService.Server.Services.DominationService | MS (Service) | Control points (-1..1 progress, owner), team score ticking | GameConfig, TeamConfig |
| `src/server/Services/SurvivalService.luau` | ServerScriptService.Server.Services.SurvivalService | MS (Service) | Bot waves, host vitality | BotService (weapons), MapService, Zones |
| `src/server/Match/Zones.luau` | ServerScriptService.Server.Match.Zones | MS (helper) | Zone occupancy (players + bots), bot goal helper | BotService (optional) |
| `src/server/Services/ProfileService.luau` | ServerScriptService.Server.Services.ProfileService | MS (Service) | DataStore profiles, XP/levels, stat tracking | ProgressionConfig, DamageService (optional), ObjectiveService, MatchService |
| `src/shared/Config/CosmeticsConfig.luau` | ReplicatedStorage.Shared.Config.CosmeticsConfig | MS | Strain definitions + unlock levels | — |
| `src/shared/Config/ProgressionConfig.luau` | ReplicatedStorage.Shared.Config.ProgressionConfig | MS | XP rewards, level curve, DataStore name | — |
| `src/server/Maps/BrainStage.luau` | ServerScriptService.Server.Maps.BrainStage | MS (map) | Stage 3 (final) map | MapKit |
| `src/server/Maps/NoseStage.luau` | ServerScriptService.Server.Maps.NoseStage | MS (map) | Stage 2 map | MapKit |
| `src/client/Controllers/CinematicController.luau` | StarterPlayerScripts.Client.Controllers.CinematicController | MS (Controller) | Local-only defeat cutscene | Remotes (Notify), CameraController |
| `src/client/Controllers/ScoreboardController.luau` | StarterPlayerScripts.Client.Controllers.ScoreboardController | MS (Controller) | Builds PlayerGui.Scoreboard; reads Kills/Deaths/Assists + Match attrs | TeamConfig, Remotes, CinematicController |
| `src/client/Controllers/HudController.luau` |
| Layered animation slots (locomotion + action), ready for real animation ids | Done (all slots empty) | `src/client/Controllers/AnimationController.luau`, `src/shared/Config/AnimationConfig.luau` |
| Movement: momentum accel/decel, sprint, crouch, slide (slope-aware, steerable), prone, jump (coyote, buffer, slide-jump carry), hard landing, mantle, vault, lean | Done | `src/client/Controllers/MovementController.luau` |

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
| `src/client/Controllers/CameraController.luau` | StarterPlayerScripts.Client.Controllers.CameraController | MS (Controller) | Custom first-person camera + effects + public recoil/FOV/sensitivity API | CameraConfig, MovementConfig, Spring |
| `src/client/Controllers/MovementController.luau` | StarterPlayerScripts.Client.Controllers.MovementController | MS (Controller) | Client movement simulation, stance input, mantle/vault, lean, sends StanceChanged/LookUpdate | MovementConfig, Remotes, CameraController, PlayerModule ControlModule |
| `src/client/Controllers/AnimationController.luau` | StarterPlayerScripts.Client.Controllers.AnimationController | MS (Controller) | Plays/blends locomotion + action animation slots | AnimationConfig, MovementController |
| `src/shared/Config/AnimationConfig.luau` | ReplicatedStorage.Shared.Config.AnimationConfig | MS | Animation slot ids (empty), reference speeds | — |
| `src/client/Controllers/EnvironmentController.luau` | StarterPlayerScripts.Client.Controllers.EnvironmentController | MS (Controller) | Animates tagged map parts locally (Sway/Pulse/Flow) | CollectionService |
| `src/server/Services/DominationService.luau` | ServerScriptService.Server.Services.DominationService | MS (Service) | Control points (-1..1 progress, owner), team score ticking | GameConfig, TeamConfig |
| `src/server/Services/SurvivalService.luau` | ServerScriptService.Server.Services.SurvivalService | MS (Service) | Bot waves, host vitality | BotService (weapons), MapService, Zones |
| `src/server/Match/Zones.luau` | ServerScriptService.Server.Match.Zones | MS (helper) | Zone occupancy (players + bots), bot goal helper | BotService (optional) |
| `src/server/Services/ProfileService.luau` | ServerScriptService.Server.Services.ProfileService | MS (Service) | DataStore profiles, XP/levels, stat tracking | ProgressionConfig, DamageService (optional), ObjectiveService, MatchService |
| `src/shared/Config/CosmeticsConfig.luau` | ReplicatedStorage.Shared.Config.CosmeticsConfig | MS | Strain definitions + unlock levels | — |
| `src/shared/Config/ProgressionConfig.luau` | ReplicatedStorage.Shared.Config.ProgressionConfig | MS | XP rewards, level curve, DataStore name | — |
| `src/server/Maps/BrainStage.luau` | ServerScriptService.Server.Maps.BrainStage | MS (map) | Stage 3 (final) map | MapKit |
| `src/server/Maps/NoseStage.luau` | ServerScriptService.Server.Maps.NoseStage | MS (map) | Stage 2 map | MapKit |
| `src/client/Controllers/CinematicController.luau` | StarterPlayerScripts.Client.Controllers.CinematicController | MS (Controller) | Local-only defeat cutscene | Remotes (Notify), CameraController |
| `src/client/Controllers/ScoreboardController.luau` | StarterPlayerScripts.Client.Controllers.ScoreboardController | MS (Controller) | Builds PlayerGui.Scoreboard; reads Kills/Deaths/Assists + Match attrs | TeamConfig, Remotes, CinematicController |
| `src/client/Controllers/HudController.luau` | StarterPlayerScripts.Client.Controllers.HudController | MS (Controller) | Builds PlayerGui.MatchHud, reads Match attributes, Notify banners, team menu | TeamConfig, Remotes, CameraController |
| `src/client/Controllers/CharacterPoseController.luau` | StarterPlayerScripts.Client.Controllers.CharacterPoseController | MS (Controller) | Smooth third-person poses for every character | CharacterPose, MovementController, CameraController |
| `src/server/Services/MatchService.luau` | ServerScriptService.Server.Services.MatchService | MS (Service) | Match/stage state machine, timers, scores, Notify events | MapService, TeamService, CharacterService, ObjectiveService, DamageService (optional) |
| `src/server/Services/ObjectiveService.luau` | ServerScriptService.Server.Services.ObjectiveService | MS (Service) | Capture zones + core health, rings/beacons, replicated objective attributes | GameConfig, TeamConfig |
| `src/server/Maps/SkinStage.luau` | ServerScriptService.Server.Maps.SkinStage | MS (map) | Stage 1 map, spawns, objectives, lighting | MapKit |
| `src/server/Maps/ProvingGrounds.luau` | ServerScriptService.Server.Maps.ProvingGrounds | MS (map) | Movement test course / default map | MapKit |

## Remotes (ReplicatedStorage.Remotes, created at runtime)
| Name | Kind | Direction | Payload | Validated by |
|---|---|---|---|---|
| StanceChanged | RemoteEvent | C→S, S→C | stance: string (S→C = correction) | MovementService (rate limit, slide speed) |
| LookUpdate | UnreliableRemoteEvent | C→S | pitch: number, lean: number | MovementService (clamp, quantize, throttle) |
| RequestStrain | RemoteFunction | C→S | team, strainId → (ok, message) | ProfileService (level check) |
| RequestTeam | RemoteFunction | C→S | team: string → (ok, team) | TeamService (balance, 1/s limit) |
| MatchState | RemoteEvent | S→C | state table | — |
| Notify | RemoteEvent | S→C | kind, payload: StageStart {Index,Count,Title,Subtitle}, ObjectiveCaptured {Index,Name,Kind}, StageWon {Index,Title}, MatchEnd {Winner,Reason,Cinematic}, XP {Amount,Reason,Level,LeveledUp} (to one player) | — |

## Client APIs (for weapons/abilities/UI)
- `CameraController`: `GetLook()`, `GetLookCFrame()`, `IsFirstPerson()`, `AddRecoil(pitchDeg, yawDeg)` (persistent), `Kick(p, y, r)` (spring), `SetFovOverride(source, fov|nil)`, `SetSensitivityMultiplier(source, m|nil)`, `SetMouseUnlocked(source, bool)`.
- `MovementController`: `GetState()` → {Stance, IsSprinting, IsSliding, IsAirborne, IsMantling, Speed, Lean}, `SetSpeedMultiplier(source, m|nil)`, `SetSprintBlocked(source, bool)`, `StateChanged` signal.
- Pose ownership: `CharacterPoseController` writes C0 of Root, Waist, Neck, hips, knees, shoulders every frame. Weapon arm poses should use Motor6D.Transform or extend `CharacterPose` rather than also writing C0.

## Replicated attributes (contract between systems)
| On | Attribute | Type | Set by | Meaning |
|---|---|---|---|---|
| Player | Team | string | TeamService | "Immune" or "Pathogen" |
| Character | Team | string | CharacterService | Faction of this body |
| Character | Stance | string | MovementService | Stand / Crouch / Prone / Slide |
| Character | Lean | number | MovementService | -1..1 |
| Character | LookPitch | number | MovementService | radians, + up |
| Character | SpawnProtected | bool | CharacterService | Combat must ignore damage while true |
| Player | Level, XP, XPToNext | number | ProfileService | Progression (UI) |
| Player | StrainImmune, StrainPathogen | string | ProfileService | Selected cosmetic strain per faction |
| Humanoid | BaseHipHeight | number | CharacterService | HipHeight before stance offsets |
| Motor6D | BaseC0 | CFrame | CharacterPose.tagBase | Original joint C0 for the pose layer |

Match state: attributes on `ReplicatedStorage.Match` (Phase, PhaseEndsAt [server time], Mode, ScoreImmune, ScorePathogen, ScoreTarget, Wave, WaveCount, HostVitality, HostVitalityMax, BotsRemaining, StageIndex, StageCount, StageId, StageTitle, StageSubtitle, Attackers, Defenders, Winner, KillsImmune, KillsPathogen, WaitingForPlayers) and per objective on `ReplicatedStorage.Match.Objectives.<n>` (Id, Name, Kind, Order, Position, Radius, Progress, Contested, Captured, Active, Attackers, Defenders, Health, MaxHealth; Domination points: Kind="Control", Owner, Progress -1..1).
Map tags/attributes: CollectionService tags `Sway` (SwayAngle, SwaySpeed), `Pulse` (PulseScale, PulseSpeed), `Flow` (FlowDistance, FlowSpeed); floor attribute `SpeedMultiplier`. Never tag colliding parts with Sway/Flow.
Objective cores: the core's visual part has attribute `ObjectiveCore = true`; weapons should call `ObjectiveService:DamageCore(player, amount)` when hitting it.

Character visuals: all parts under `Character.FactionBody` are CanQuery=false; raycast hits land on the real R15 parts (Head = headshot).

## Asset dependencies
No external assets yet. Everything visual is built from primitives in code.
Needed later (Risto to create/upload; never invent IDs):
- Animations (paste ids into `AnimationConfig.Slots`; when all locomotion slots are filled the stock Animate script is disabled automatically): Idle, Walk, Run, Sprint, CrouchIdle, CrouchWalk, ProneIdle, ProneCrawl, Slide, Fall, Mantle, Vault, LandHard; per-weapon hold/reload/inspect, hit react, death.
- Sounds: footsteps per surface, slide, land, every weapon fire/reload/impact, hit marker, kill confirm, UI.
- Meshes (optional upgrade): faction bodies, weapon models.
- Foundation sounds (none wired yet; hook points noted): footsteps per surface + slide loop + landing thud (MovementController), mantle grunt, lean cloth rustle, objective capture/lost stingers and stage-start horn (HudController onNotify), wave start alarm (Survival), cinematic heartbeat/flatline beep + collapse thud (CinematicController), UI clicks (team/strain menu).

## Outstanding tasks
See `TASKS.md` (ordered). As of the first overnight session every [F] item through Phase 7 is done except:
- First Studio playtest + tuning pass (see `docs/PLAYTEST.md`) — nothing has run in Studio yet.
- Audio pass (blocked on real sound assets).
- Performance pass with 16+ players (needs a live server test).

## Known issues / limitations
- Not yet play-tested in Studio (no Studio in the build environment); code passes `luau-lsp analyze` with Roblox types. First test pass should tune MovementConfig / CameraConfig and the pose angles in CharacterPose.
- Default R15 Animate script still plays the stock walk/run; procedural pose layers on top. Real animations are an asset dependency.
- Faction bodies are larger than the R15 hitbox (visual blob vs. hit parts). Revisit when real models exist.
- Ladder climbing is disabled (conflicts with mantle).
- Profiles save only when DataStores are reachable. In Studio enable Game Settings → Security → "Enable Studio Access to API Services" to test saving.

## Weapons & combat (maintained by the weapons thread)
Full design + balance tables: `docs/WEAPONS.md`.

### Systems
| System | Status | Files |
|---|---|---|
| Weapon data + registry (19 weapons, both factions) | Done | `src/shared/Weapons/Definitions/**`, `WeaponRegistry`, `WeaponTypes` |
| Shared ballistics (seeded spread, projectile step, hit zones) | Done | `src/shared/Weapons/Ballistics.luau` |
| Placeholder weapon models from parts | Done | `src/shared/Weapons/ModelBuilder.luau` |
| Server weapon authority (ammo, reload, equip, fire rate, spread floor) | Done | `src/server/Combat/WeaponService.luau` |
| Hit validation + lag compensation (rewind-lite) | Done | `HitValidation.luau`, `PositionHistoryService.luau` |
| Damage, death, kill credit, assists, kill feed | Done | `DamageService.luau` |
| Status effects (Infected, ViralLoad, Spored, Corroded, Opsonized, Mutated, Boosted) | Done | `StatusService.luau`, `Shared/Weapons/StatusEffects.luau` |
| Server projectiles (launchers, cannons, grenades, split bomblets) | Done | `ProjectileService.luau` |
| Lingering zones (toxic cloud, acid pool, hazes) | Done | `ZoneService.luau` |
| Client weapons (input, prediction, ADS, recoil, sprint-to-fire, speed multipliers) | Done | `src/client/Weapons/WeaponController.luau` |
| First-person viewmodel from parts (sway, bob, kick, reload/equip/inspect curves) | Done | `src/client/Weapons/Viewmodel.luau` |
| Combat VFX (tracers, flashes, impacts, explosions, zones, projectile copies, reveal outlines) | Done | `CombatFx.luau`, `CombatFxController.luau` |
| Per-weapon VFX styles (muzzle/tracer/impact/explosion per weapon) + team elimination effects (Pathogen capsid burst, Immune cell lysis) | Done | `VfxProfiles.luau`, `CombatFx.shot/explosionFor/elimination` |
| Combat HUD (health, ammo, crosshair, hitmarkers, kill feed, damage indicators, scope, statuses) | Done | `src/client/Weapons/LoadoutMenuController.luau` | MS (Controller) | Class selection ScreenGui "LoadoutMenu" (B / D-pad up) | Loadouts, CameraController |
| `src/client/Weapons/CombatHudController.luau` |
| Class/loadout menu (key B) | Done | `src/client/Weapons/LoadoutMenuController.luau`, `WeaponService` RequestLoadout |
| Ammo resupply stations (tag/attribute "AmmoResupply") | Done | `src/server/Combat/ResupplyService.luau` |
| Combat bots (pathfinding, LOS targeting, real weapons incl. launchers/cannons with drop-compensated aim, grenade throws; 3 enemy bots auto-spawn in Studio) | Done | `src/server/Combat/BotService.luau` |
| Training dummies (Studio only) | Done | `src/server/Combat/AbilityService.luau` | MS (Service) | Validates ability use + cooldowns, runs heal/status/barrier/trap/decoy effects | WeaponService, StatusService, DamageService, ZoneService, CharacterVisuals (optional) |
| `src/server/Combat/ResupplyService.luau` | MS (Service) | Refills reserve ammo + grenades near tagged stations (15 s cooldown) | WeaponService |
| `src/server/Combat/BotService.luau` | MS (Service) | NPC soldiers: Spawn/DespawnAll/SetGoal/Count, BotKilled signal | DamageService, StatusService, ProjectileService, MapService (optional), CharacterVisuals (optional) |
| `src/server/Combat/TrainingDummyService.luau` |
| Abilities (Healing Capsule, Antibody Shield, Immune Boost / Mutation, Infectious Trap, Replication Decoy) | Done | `src/server/Combat/AbilityService.luau`, `Shared/Weapons/Abilities.luau` |

### Script inventory (weapons)
| Path (repo) | Type | Purpose | Depends on |
|---|---|---|---|
| `src/shared/Weapons/CombatConfig.luau` | MS | Global combat + anti-cheat tunables | — |
| `src/shared/Weapons/WeaponTypes.luau` | MS | Type definitions for weapon data | — |
| `src/shared/Weapons/WeaponRegistry.luau` | MS | Loads/validates/freezes Definitions; damage falloff, fire interval | WeaponTypes, Definitions |
| `src/shared/Weapons/Definitions/{Immune,Pathogen}/*.luau` | MS (data) | One file per weapon | — |
| `src/shared/Weapons/Ballistics.luau` | MS | Seeded pellet spread, projectile integration, hit zones | CombatConfig |
| `src/shared/Weapons/ModelBuilder.luau` | MS | Builds weapon models + FP arms from parts (Handle + Muzzle/Aim/LeftGrip attachments) | WeaponTypes |
| `src/shared/Weapons/StatusEffects.luau` | MS (data) | Status effect definitions | — |
| `src/shared/Weapons/Loadouts.luau` | MS (data) | Default + per-class loadouts | — |
| `src/shared/Weapons/Abilities.luau` | MS (data) | Ability definitions | — |
| `src/shared/Weapons/Unlocks.luau` | MS (data) | Class unlock levels (reads player attribute Level from ProfileService); all unlocked in Studio | — |
| `src/shared/Weapons/SoundLibrary.luau` | MS | Logical sound names → SoundIds (all empty until real assets exist) | — |
| `src/server/Combat/CombatUtil.luau` | MS (helper) | Teams, targets, rate limiter, world raycast params, payload guards | CombatConfig |
| `src/server/Combat/HitValidation.luau` | MS (helper) | Validates one hitscan claim (ray, range, rewound hitbox, LOS) | Ballistics, CombatUtil |
| `src/server/Combat/PositionHistoryService.luau` | MS (Service) | 30 Hz root CFrame history for rewind | CombatUtil |
| `src/server/Combat/DamageService.luau` | MS (Service) | ApplyDamage/Heal (player or NPC attackers), deaths, Kills/Deaths/Assists, kill feed, `Killed` (player victims) + `NpcKilled` signals | Remotes, Signal |
| `src/server/Combat/StatusService.luau` | MS (Service) | Applies/ticks statuses, publishes attributes | DamageService |
| `src/server/Combat/WeaponService.luau` | MS (Service) | Loadouts, ammo, reload, equip, fire validation, world models, ShotFx | all of the above, CharacterService (optional) |
| `src/server/Combat/ProjectileService.luau` | MS (Service) | Server projectile sim, explosions, destructible objects; `LaunchFromBot` for NPC shooters | DamageService, StatusService, ZoneService |
| `src/server/Combat/ZoneService.luau` | MS (Service) | Lingering area damage/heal/status zones | DamageService, StatusService |
| `src/server/Combat/TrainingDummyService.luau` | MS (Service) | Studio-only R15 test dummies in workspace.CombatNPCs | MapService (optional) |
| `src/client/Weapons/WeaponController.luau` | MS (Controller) | Input, client prediction, firing, ADS, recoil, HUD state API | CameraController, MovementController, Viewmodel, CombatFx, CombatFxController |
| `src/client/Weapons/Viewmodel.luau` | MS (helper) | First-person weapon + arms, procedural animation layers | ModelBuilder, Spring |
| `src/client/Weapons/CombatFx.luau` | MS (helper) | Cosmetic effects built from parts/default particles; styled `shot`, `explosionFor`, `elimination` | WeaponRegistry, VfxProfiles |
| `src/shared/Weapons/VfxProfiles.luau` | MS (data) | Per-weapon VFX style names (muzzle, tracer, impact, explosion, tracerEvery) | — |
| `src/client/Weapons/CombatFxController.luau` | MS (Controller) | Replicated shots/projectiles/explosions/zones, reveal highlights, projectile prediction | CombatFx, Ballistics |
| `src/client/Weapons/CombatHudController.luau` | MS (Controller) | ScreenGui "CombatHud" (bottom corners, center, top-right; top-center left free for MatchHud) | WeaponController |

### Remotes (weapons)
| Name | Kind | Direction | Payload | Validated by |
|---|---|---|---|---|
| WeaponAction | RemoteEvent | C→S | action, arg | WeaponService (rate limit, state) |
| WeaponFire | RemoteEvent | C→S | {id, seq, origin, aim, spread, seed, hits} | WeaponService + HitValidation |
| WeaponThrow | RemoteEvent | C→S | origin, aim | WeaponService (count, cooldown, origin) |
| WeaponState | RemoteEvent | S→C | inventory snapshot | — |
| CombatFeedback | RemoteEvent | S→C | "hit"/"kill"/"assist"/"damaged"/"reject", data | — |
| KillFeed | RemoteEvent | S→all | entry | — |
| ShotFx | UnreliableRemoteEvent | S→all (shooter ignores its own) | shooter, weaponId, origin, endpoints | — |
| ProjectileFx | RemoteEvent | S→all | "spawn"/"explode"/"end"/"zone", data | — |
| RequestLoadout | RemoteFunction | C→S | className → (ok, message) | WeaponService (1/s, faction class list, SetLoadout validation) |
| AbilityUse | RemoteEvent | C→S | abilityId | AbilityService (rate limit, loadout match, faction, cooldown) |

### Attributes (weapons)
| On | Attribute | Set by | Meaning |
|---|---|---|---|
| Player | Kills / Deaths / Assists | DamageService | Scoreboard stats |
| Character | EquippedWeapon | WeaponService | Weapon id in hand |
| Character | Aiming / Charging | WeaponService | ADS / cannon charging (third-person pose + fx) |
| Character | WeaponSpeedMultiplier | WeaponService | Weapon × ADS × status speed factor (for server speed check) |
| Character | StatusSpeedMultiplier / DamageTakenMultiplier | StatusService | Status modifiers |
| Character | Status_<Kind> | StatusService | Stacks of an active status |
| Character | RevealedTo | StatusService | Team that sees this character outlined |
| Character | LastAttacker | DamageService | UserId for DoT kill credit |
| NPC model | IsBot | BotService | Combat bot (Kills count on scoreboard; never fires DamageService.Killed) |
| NPC model | IsDecoy | AbilityService | Replication Decoy; its death never counts as a kill or fires Killed |
| Player | Class | WeaponService | Selected class name (cleared on team change) |
| Character | PathogenType | WeaponService | From Loadouts.ClassTags (Bacterium/Toxic/Armored = "Bacteria"); Antibiotic bonus |
| Any part | Hitzone | (optional, rigs) | Override "Head"/"Body"/"Limb" |
| Any part | ObjectiveCore | ObjectiveService | Weapon hits/explosions call ObjectiveService:DamageCore |
| Any BasePart | AmmoResupply (attr or CollectionService tag), optional Team | Maps | Ammo station for ResupplyService |
| Character | Reloading | WeaponService | True while reloading (third-person reload gesture) |
| CombatObjects child | Health / Team | AbilityService | Destructible barrier/trap; bullets + explosions damage it |

Workspace folders (weapons): `CombatNPCs` (damageable NPCs: dummies, decoys), `CombatObjects` (barriers, traps),
`CombatFx` (server cosmetic parts, excluded from raycasts), `ClientFx` (client-local effects).

### Asset dependencies (weapons)
All weapon models are code-built placeholders. Every `SoundLibrary` entry is empty until real sounds are chosen: fire per weapon class, reload/shell/bolt, explosion/splash, hitmarker/headshot/kill confirm, damage taken, ability cues. Optional later: weapon meshes (drop a model with Handle + Muzzle/Aim/LeftGrip attachments into ReplicatedStorage.Assets.Weapons.<WeaponId>), reload/inspect animations.
