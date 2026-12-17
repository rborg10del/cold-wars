# PROJECT STATE — running record

**Read this before every task. Update it in the same commit as any change.**
Last updated: 2026-12-17 (Studio playtest fixes: match loop crash on Lighting.Technology, movement hang on missing PlayerScripts.PlayerModule, D31)

> **Overhaul in progress** (after Risto's first playtest). Plan and order: `docs/OVERHAUL_PLAN.md`; checklist: TASKS.md Phase 10.

## Implemented systems
| System | Status | Files |
|---|---|---|
| Bootstrap + lifecycle loader | Done | `src/server/Main.server.luau`, `src/client/Main.client.luau`, `src/shared/Util/Loader.luau` |
| Remote registry | Done | `src/shared/Net/Remotes.luau` |
| Teams (Immune vs Pathogen, 15 per side, pick either side while it has < 15 players, mid-match switch with 20 s cooldown in bot-fill modes; `TeamService:RequestTeam(player, team)` for server callers like JOIN pads) | Done | `src/server/Services/TeamService.luau`, `src/shared/Config/TeamConfig.luau` |
| 15 v 15 bot fill (D28): every seat not held by a deployed player gets a BotService bot in Invasion/Domination/Elimination (StageIntro + Stage); fresh bots each stage; classes cycle through Loadouts.Classes; spawns staggered 3 per 0.5 s alternating sides; `MaxFillBots` 28; bot kills count toward team kills | Done (untested in Studio) | `src/server/Services/BotFillService.luau`, `TeamConfig` BotFill*, MatchService kill tally |
| Ambience sound beds per map (SoundConfig.Ambience, crossfade, SoundGroup "Ambience", "Ambience volume" setting, breathing bed follows the breath) | Done (no ids) | `AmbienceController`, `SoundConfig`, `SettingsConfig` |
| Character spawning, respawn, spawn protection | Done | `src/server/Services/CharacterService.luau` |
| Placeholder faction bodies (WBC blob / spiked virus) | Done | `src/server/Characters/CharacterVisuals.luau` |
| Map loading + spawn selection | Done | `src/server/Services/MapService.luau`, `src/server/Maps/*` |
| Lobby world "The Artery": the training course inside a blood vessel (arched endothelium walls, elastin bands pulsing on the heartbeat, valve end caps, route-labelled branch openings, streaming blood cells, heart beacon); default `GameConfig.LobbyMap` | Done | `src/server/Maps/VesselHub.luau` (+ `ProvingGrounds.buildCourse`) |
| Proving Grounds test map (mantle walls, vault rails, slide ramp, crawl tunnels, cover, climb tower, dive lane, two-sided tutorial signs at each station) | Done | `src/server/Maps/ProvingGrounds.luau` |
| Tactical dive (sprint + Z: launch forward, belly-land into prone) and contextual climbing (walk into a `Climbable` vine: up/down/sideways, SPACE jumps off, C lets go, mantles over the top; others see a hand-over-hand climb pose via the replicated `Climbing` character attribute); vines on Brain glial decks, Nose shelf fronts, Skin bridge crates and a Proving Grounds climb tower | Done (client) | `src/client/Controllers/MovementController.luau`, `MovementConfig` Dive*/Climb*, `MapKit.climbVine` |
| Server movement validation (stance, hip height, hitbox pose, lean/pitch replication, speed check) | Done | `src/server/Services/MovementService.luau` |
| Procedural animation: stance layer (stance/lean/pitch/weapon arms, server snap + client blend) + gait layer (walk/run/sprint stride, crouch-walk, prone crawl, airborne tuck, landing squat, idle breathing) for players, bots and decoys; stock Animate script removed so the default Roblox walk never shows | Done (client) | `src/shared/Movement/CharacterPose.luau`, `src/client/Controllers/CharacterPoseController.luau` |
| Hybrid camera: scriptable first-person (bob, strafe tilt, landing spring, lean offset/roll, slide roll, sprint/slide FOV), death cam, debug third-person (V), recoil/FOV/sensitivity API | Done | `src/client/Controllers/CameraController.luau` |
| Match state machine: Lobby → Stage intro → Stage (timer, objectives) → transition → … → End; replicated via ReplicatedStorage.Match attributes | Done | `src/server/Services/MatchService.luau` |
| Objectives: ordered capture zones + destructible cores, forward spawns, bonus time | Done | `src/server/Services/ObjectiveService.luau` |
| Arena map "The Skin" (400×940), **rebuilt on Terrain** after the first playtest (old block tiles had seams players fell into): one continuous rolling skin surface, pimple hills (whitehead tips), the mole, wrinkle trenches, pores, pore tunnel, fallen-hair bridge (terrain capsule + ramps), rounded stratum ridge with three gates, follicle bowl (A) + keratin ledges, sweat gland bowl, membrane ridge, core mound (B); Look "Face" | Done (untested in Studio) | `src/server/Maps/SkinStage.luau`, `TerrainKit` |
| Stage 2 "The Nostril" (overhaul): nasal cavity sculpted in smooth Terrain (TerrainKit), ~330 wide, climbs 40 studs from the nostril (+Z, daylight) to the deep cavity; septum ledge, inferior turbinate ridge + tunnel, septum arch over A, middle turbinate high walk + meatus channel, bony olfactory plateau with core + rising tunnel; nasal hair forest, cilia clumps (vault height), mucus curtain choke, mucus pools; Look "Nostril" | Done (untested in Studio) | `src/server/Maps/NostrilStage.luau`, `TerrainKit`, `LookConfig` |
| Stage 3 "The Lungs" (overhaul): airways sculpted in Terrain (tissue shells carved hollow): trachea with cartilage rings, carina junction (A) + shelf, two bronchi with cross bronchioles, alveolar chamber with walkable sac clusters, capillary bridges, mucus plugs, Alveolar Exchange core (B); Look "Lungs"; backdrop: roof cilia, breathing air sacs, capillary flow, oxygen motes, larynx | Done (untested in Studio) | `src/server/Maps/LungStage.luau`, `TerrainKit`, `LookConfig`, `World/Backdrops` |
| Old Stage 2 "The Nose" part-built cavern | **Removed** (overhaul, replaced by NostrilStage; Stage 1 "The Nose" is now the outside of the nose, to be built) | — |
| Stage 1 "The Nose" (outside, overhaul): the giant face in smooth Terrain: lip roll start, philtrum groove + philtral ridges, cheek lanes with pores/crease trenches/flake cover/sweat films, the mole, Nasal Sill (A), alar ledges, leaning nose mountain with two nostril caves joined through the columella, Vestibule core (B) in the right nostril; Look "Face" (open sky) | Done (untested in Studio) | `src/server/Maps/NoseStage.luau` |
| Stage looks: per-stage Lighting (Future) + Atmosphere + Bloom + grade + sun rays + depth of field + Terrain material colours, applied by MapService from a map's `Look` id | Done | `src/shared/Config/LookConfig.luau`, MapService `applyLook` |
| Terrain sculpting: signed-distance shapes (sphere, ellipsoid, tapered capsule, rounded box, slab/ramp, noise), smooth union/carve/paint, two-level chunk culling, hollow deep tissue, yields every 25 ms; `groundY` for placing props on the generated floor | Done | `src/server/Maps/TerrainKit.luau` |
| Living backdrop (client-only): per-map builders of giant decorative geometry animated with BulkMoveTo (sway, flow, drift) and size pulses on the heartbeat/breath; Nose: cheeks, brow, two eyes with blinking lids and lashes, lower lip, drifting flakes; Nostril: outside face + giant hairs through the nostril, hanging mucosa lobes, roof vessels with flowing cells, throat chamber with giant cilia in a metachronal wave, airborne particles on the breath | Done (untested in Studio) | `src/client/Controllers/BackdropController.luau`, `src/client/World/Backdrops.luau` |
| Host breathing cycle (maps with `BreathRate`): motes pushed toward the throat on inhale, backdrop swells; `AmbienceController:GetBreath()` | Done | AmbienceController, AmbienceConfig |
| Arena map "The Brain" (was Stage 3; cortex, lane gyri and edge gyri now smooth Terrain with sulci grooves, Look "Brain"; props rounded) (360×900: gyri lane ridges, glial towers + walkable myelinated axon bridges with racing impulses, neurons with dendrite trees, blood vessels with flowing RBCs, synaptic cleft capture, Neural Core, mid-lane nodule chain, walkable gyrus ridgeline by the core) | Done | `src/server/Maps/BrainStage.luau` |
| Weapon hold/aim arm pose layer (reads EquippedWeapon / Aiming attributes) | Done | CharacterPose, CharacterPoseController, MovementService |
| Stage transitions: breach-tunnel cinematic during StageTransition (destination-tinted tissue tunnel, membrane punch-through, white hold until the next map is up) + StageIntro flyover from the attackers' side over the first objective into first person; skippable, "StageCinematics" setting | Done | `src/client/Controllers/TransitionController.luau`, `src/shared/Config/CinematicConfig.luau`, MapService `Focus` attribute, MatchService StageWon payload |
| Host-defeat cinematic (giant classic human, vitals monitor, X eyes, physics ragdoll, letterbox), plays when Pathogens win the final stage | Done | `src/client/Controllers/TransitionController.luau` | StarterPlayerScripts.Client.Controllers.TransitionController | MS (Controller) | Breach tunnel + stage intro flyover cinematics | CinematicConfig, AmbienceConfig, GameConfig, CameraController, SettingsController, TitleController, CinematicController, SoundController |
| `src/shared/Config/CinematicConfig.luau` | ReplicatedStorage.Shared.Config.CinematicConfig | MS (config) | Breach/flyover tunables | — |
| `src/client/Controllers/CinematicController.luau` (+ CameraController:SetCinematic, MatchEnd payload `Cinematic`) |
| Scoreboard (hold Tab) + automatic match-end screen with MVP; default PlayerList disabled | Done | `src/client/Controllers/ScoreboardController.luau` |
| Player profiles (DataStore): XP, level, lifetime stats; XP for kills/assists/objectives/stage/match; XP toast | Done | `src/server/Services/ProfileService.luau`, `src/shared/Config/ProgressionConfig.luau`, HudController |
| Ammo resupply stations in every map (weapons ResupplyService hook) | Done | `MapKit.resupply` |
| Game modes rotating per match: Invasion (3 stages), Domination (3 control points, score race), Elimination (kill race) on a random stage map | Done | MatchService, `src/server/Services/DominationService.luau`, map `ArenaSpawns` / `ControlPoints`, HUD |
| Cosmetic strains (level-unlocked detail colors per faction, saved in profile, picker in M menu) | Done | `src/shared/Config/CosmeticsConfig.luau`, ProfileService, CharacterVisuals, HudController |
| Survival mode: all players Immune vs waves of Pathogen bots marching on the map's core; host vitality drains; bot tier ramps Recruit→Regular→Veteran with Elites on the final wave; cinematic on loss | Done | `src/server/Services/SurvivalService.luau`, MatchService, TeamService.ForcedTeam, HUD |
| Zones helper: players + combat bots counted in objective/control/survival zones; bots get goals from objectives | Done | `src/server/Match/Zones.luau` |
| Per-map ambience: camera-following floating motes, host heartbeat (lub-dub light pulse, PulseSync tissue throbs with it, BPM rises as Survival vitality falls), glowing heartbeat veins laid on walkable surfaces at map load, giant out-of-bounds vistas (Skin: towering hairs + skin mounds; Brain: cortex folds) | Done | `src/shared/Config/AmbienceConfig.luau`, `src/client/Controllers/AmbienceController.luau`, `MapKit.surfaceVeins`, MapService |
| Environmental animation (CollectionService tags Sway / Pulse / Flow, client-only, attributes cached) | Done | `src/client/Controllers/AmbienceController.luau` | StarterPlayerScripts.Client.Controllers.AmbienceController | MS (Controller) | Camera motes, heartbeat light pulse, `GetHeartbeat()` | AmbienceConfig |
| Touch controls for phones/tablets: sprint toggle, crouch/slide, prone, hold-to-lean; shown only while the last input is touch; `AddButton` API with reserved slots for weapon buttons | Done | `src/client/Controllers/TouchControlsController.luau`, `src/shared/Config/TouchConfig.luau`, `MovementController:PressAction` |
| Player settings panel (P / gear): look + ADS sensitivity, FOV, camera bob, particles, heartbeat pulse; saved in the profile | Done | `src/client/Controllers/SettingsController.luau`, `src/shared/Config/SettingsConfig.luau`, ProfileService (SaveSettings) |
| Title screen once per session (orbiting map camera, heartbeat-pulsing logo, faction blurbs, DEPLOY); skipped in Studio by default | Done | `src/client/Controllers/TitleController.luau`, `GameConfig.TitleScreen` |
| Compass strip under the top HUD (cardinals, 15° ticks, active objective letters at their bearing, clamped at edges) | Done | `src/client/Controllers/CompassController.luau` |
| Daily challenges (3 per UTC day from a pool, same for everyone; XP on completion; shown under the Tab scoreboard) | Done | `src/shared/Config/ChallengeConfig.luau`, ProfileService (`Progress`), ScoreboardController |
| Map vote in the lobby for Domination/Elimination/Survival (M menu; most votes wins, ties random) | Done | MatchService (`VoteMap`), HudController |
| Foundation sound hooks (3D footsteps by surface for every body, landing, slide loop, mantle; match stingers, XP/level-up, victory/defeat, Survival heartbeat thump, cinematic flatline); all ids empty until chosen | Done (no ids) | `src/shared/Config/SoundConfig.luau`, `src/client/Controllers/SoundController.luau` |
| `src/client/Controllers/SpawnSafetyController.luau` | StarterPlayerScripts.Client.Controllers.SpawnSafetyController | MS (controller) | Holds the local root (anchored locally) after every spawn/teleport until ground under it has streamed in (StreamingEnabled fall-through fix) | GameConfig.Rescue |
| `src/client/Controllers/DeployController.luau` | StarterPlayerScripts.Client.Controllers.DeployController | MS (controller) | Bottom hint line (join / ready / L back to lobby) and the L key → ReturnToLobby | Remotes |
| Debug panel (F4, Studio or place owner only): skip phase, next mode, spawn/clear bots, +XP, respawn, progress challenges | Done | `src/server/Services/DebugService.luau`, `src/client/Controllers/DebugController.luau`, `MatchService:SkipPhase/SetNextMode` |
| Surface speed multipliers (floor part attribute `SpeedMultiplier`, e.g. mucus 0.6) | Done | MovementController |
| Match HUD: stage title + Invasion route (SKIN ▸ NOSE ▸ BRAIN), timer, team kill counts, objective pills + progress, status line, center banners, objective world markers, lobby team menu (M); faction-themed | Done | `src/client/Controllers/EnvironmentController.luau` | StarterPlayerScripts.Client.Controllers.EnvironmentController | MS (Controller) | Animates tagged map parts locally (Sway/Pulse/Flow) | CollectionService |
| Locomotion blend tree (overhaul, D23): 8-way Walk/Run/Crouch sets + Sprint/Slide/Air/Prone/Climb, speed-matched, per-state procedural fallback, one-shots Jump/Mantle/Vault/Dive/LandHard; all slots empty (docs/ANIMATION.md) | Done (no clips yet) | `src/client/Controllers/AnimationController.luau`, `src/shared/Config/AnimationConfig.luau` |
| Procedural gait v2 (overhaul): directional stepping with hip yaw + torso counter, backpedal, momentum lean/bank, ankles + elbows, sprint carry twist, idle weight shift, turn-in-place shuffle | Done (untested in Studio) | `CharacterPose.gait`, `CharacterPoseController` (local velocity, smoothed accel + turn rate) |
| Movement: momentum accel/decel, sprint, crouch, slide (slope-aware, steerable), prone, jump (coyote, buffer, slide-jump carry), hard landing, mantle, vault, lean | Done | `src/client/Controllers/MovementController.luau` |

## Script inventory
Type: S = Script, LS = LocalScript, MS = ModuleScript.

| Path (repo) | Studio path | Type | Purpose | Depends on |
|---|---|---|---|---|
| `src/shared/Config/AmbienceConfig.luau` | ReplicatedStorage.Shared.Config.AmbienceConfig | MS | Per-map motes/heartbeat/vein tunables, `beat()` envelope | — |
| `src/client/Controllers/TouchControlsController.luau` | StarterPlayerScripts.Client.Controllers.TouchControlsController | MS (Controller) | On-screen touch buttons + `AddButton` API | TouchConfig, MovementController |
| `src/shared/Config/TouchConfig.luau` | ReplicatedStorage.Shared.Config.TouchConfig | MS | Touch button sizes and reserved slots | — |
| `src/client/Controllers/SettingsController.luau` | StarterPlayerScripts.Client.Controllers.SettingsController | MS (Controller) | Settings panel, applies + saves settings, `Get`/`Changed` | SettingsConfig, CameraController, AmbienceController, Remotes |
| `src/shared/Config/SettingsConfig.luau` | ReplicatedStorage.Shared.Config.SettingsConfig | MS | Setting definitions, `sanitize`, `display` | — |
| `src/client/Controllers/TitleController.luau` | StarterPlayerScripts.Client.Controllers.TitleController | MS (Controller) | Join title screen + map orbit camera, `IsActive()` | GameConfig, TeamConfig, CameraController, MovementController, AmbienceController |
| `src/client/Controllers/CompassController.luau` | StarterPlayerScripts.Client.Controllers.CompassController | MS (Controller) | Compass strip + objective bearings (30 Hz) | CameraController, TitleController, CinematicController |
| `src/shared/Config/ChallengeConfig.luau` | ReplicatedStorage.Shared.Config.ChallengeConfig | MS | Daily challenge pool, `forDay(day)` | — |
| `src/client/Controllers/SoundController.luau` | StarterPlayerScripts.Client.Controllers.SoundController | MS (Controller) | Plays SoundConfig sounds (`Play`, `Loop`, `Footstep`) | SoundConfig |
| `src/shared/Config/SoundConfig.luau` | ReplicatedStorage.Shared.Config.SoundConfig | MS | Foundation sound ids (empty) + surface rules | — |
| `src/server/Services/DebugService.luau` | ServerScriptService.Server.Services.DebugService | MS (Service) | DebugCommand handler (Studio/owner only), sets DebugAdmin | MatchService, BotService, ProfileService, CharacterService |
| `src/client/Controllers/DebugController.luau` | StarterPlayerScripts.Client.Controllers.DebugController | MS (Controller) | F4 debug panel | GameConfig, Remotes, CameraController |
| `src/client/Controllers/MovementController.luau` | StarterPlayerScripts.Client.Controllers.MovementController | MS (Controller) | Client movement simulation, stance input, mantle/vault, lean, sends StanceChanged/LookUpdate | MovementConfig, Remotes, CameraController, PlayerModule ControlModule |
| `src/client/Controllers/AnimationController.luau` | StarterPlayerScripts.Client.Controllers.AnimationController | MS (Controller) | Removes stock Animate + suppresses its tracks; plays/blends locomotion + action slots when filled | AnimationConfig, MovementController |
| `src/shared/Config/AnimationConfig.luau` | ReplicatedStorage.Shared.Config.AnimationConfig | MS | Clip slots (empty), States/`covers`/`stateOf`, transitions, reference speeds, `Procedural` gait tunables | — |
| `src/client/Controllers/EnvironmentController.luau` | StarterPlayerScripts.Client.Controllers.EnvironmentController | MS (Controller) | Animates tagged map parts locally (Sway/Pulse/Flow) | CollectionService |
| `src/server/Services/DominationService.luau` | ServerScriptService.Server.Services.DominationService | MS (Service) | Control points (-1..1 progress, owner), team score ticking | GameConfig, TeamConfig |
| `src/server/Services/SurvivalService.luau` | ServerScriptService.Server.Services.SurvivalService | MS (Service) | Bot waves, host vitality | BotService (weapons), MapService, Zones |
| `src/server/Match/Zones.luau` | ServerScriptService.Server.Match.Zones | MS (helper) | Zone occupancy (players + bots), bot goal helper | BotService (optional) |
| `src/server/Services/ProfileService.luau` | ServerScriptService.Server.Services.ProfileService | MS (Service) | DataStore profiles, XP/levels, stat tracking, settings (SaveSettings), daily challenges (`Progress(player, key, n)`) | ProgressionConfig, SettingsConfig, ChallengeConfig, DamageService (optional), ObjectiveService, MatchService |
| `src/shared/Config/CosmeticsConfig.luau` | ReplicatedStorage.Shared.Config.CosmeticsConfig | MS | Strain definitions + unlock levels | — |
| `src/shared/Config/ProgressionConfig.luau` | ReplicatedStorage.Shared.Config.ProgressionConfig | MS | XP rewards, level curve, DataStore name | — |
| `src/server/Maps/BrainStage.luau` | ServerScriptService.Server.Maps.BrainStage | MS (map) | Arena map (was Stage 3), Terrain cortex | MapKit, TerrainKit |
| `src/server/Maps/NoseStage.luau` | ServerScriptService.Server.Maps.NoseStage | MS (map) | Stage 1 map (Terrain, outside the nose) | MapKit, TerrainKit |
| `src/server/Maps/NostrilStage.luau` | ServerScriptService.Server.Maps.NostrilStage | MS (map) | Stage 2 map (Terrain) | MapKit, TerrainKit |
| `src/server/Maps/LungStage.luau` | ServerScriptService.Server.Maps.LungStage | MS (map) | Stage 3 map (Terrain) | MapKit, TerrainKit |
| `src/server/Maps/TerrainKit.luau` | ServerScriptService.Server.Maps.TerrainKit | MS (helper) | SDF terrain sculptor (`new`, `add`, `carve`, `paint`, `write`, `groundY`, shapes) | — |
| `src/shared/Config/LookConfig.luau` | ReplicatedStorage.Shared.Config.LookConfig | MS (config) | Stage art direction: lighting, post FX, terrain colours | — |
| `src/client/Controllers/BackdropController.luau` | StarterPlayerScripts.Client.Controllers.BackdropController | MS (Controller) | Builds/animates the client-only living backdrop per map | World/Backdrops, AmbienceController |
| `src/client/World/Backdrops.luau` | StarterPlayerScripts.Client.World.Backdrops | MS (helper) | Per-map backdrop builders (keyed by map module name) | — |
| `src/client/Controllers/CinematicController.luau` | StarterPlayerScripts.Client.Controllers.CinematicController | MS (Controller) | Local-only defeat cutscene | Remotes (Notify), CameraController |
| `src/client/Controllers/ScoreboardController.luau` | StarterPlayerScripts.Client.Controllers.ScoreboardController | MS (Controller) | Builds PlayerGui.Scoreboard; reads Kills/Deaths/Assists + Match attrs | TeamConfig, Remotes, CinematicController |
| `src/client/Controllers/HudController.luau` | StarterPlayerScripts.Client.Controllers.HudController | MS (Controller) | Builds PlayerGui.MatchHud, reads Match attributes, Notify banners, team menu | TeamConfig, Remotes, CameraController |
| `src/client/Controllers/CharacterPoseController.luau` | StarterPlayerScripts.Client.Controllers.CharacterPoseController | MS (Controller) | Stance + gait layers on every player/bot/decoy body (C0) | CharacterPose, AnimationConfig, MovementController, CameraController |
| `src/server/Services/MatchService.luau` | ServerScriptService.Server.Services.MatchService | MS (Service) | Match/stage state machine, timers, scores, Notify events | MapService, TeamService, CharacterService, ObjectiveService, DamageService (optional) |
| `src/server/Services/LobbyVoteService.luau` | ServerScriptService.Server.Services.LobbyVoteService | MS (service) | Physical map vote in the lobby: round pads on an arc at the lobby map's `VoteArea`, one per Match.VoteOptions; standing on one calls MatchService:CastVote; live counts, leader glows; Invasion shows the route sign. Tunables `GameConfig.LobbyVote` | MatchService, MapService, GameConfig |
| `src/server/Services/RescueService.luau` | ServerScriptService.Server.Services.RescueService | MS (service) | Safety net: bodies below the map KillY go back to their spawn; torso stuck inside solid terrain for 4 checks is lifted onto the surface. Tunables `GameConfig.Rescue` | CharacterService (Place), MapService |
| `src/server/Services/DeployService.luau` | ServerScriptService.Server.Services.DeployService | MS (service) | Join the fight when you choose: JOIN IMMUNE / JOIN THE FIGHT / JOIN PATHOGEN pads at the lobby `DeployArea` set Player attribute `Deployed` (+ side via TeamService:RequestTeam); ReturnToLobby remote (key L) clears it. Tunables `GameConfig.Deploy` | MapService, CharacterService, TeamService |
| `src/server/Services/ObjectiveService.luau` | ServerScriptService.Server.Services.ObjectiveService | MS (Service) | Capture zones + core health, rings/beacons, replicated objective attributes | GameConfig, TeamConfig |
| `src/server/Maps/SkinStage.luau` | ServerScriptService.Server.Maps.SkinStage | MS (map) | Arena map (Terrain), spawns, objectives | MapKit, TerrainKit |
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
| `src/shared/Movement/CharacterPose.luau` | ReplicatedStorage.Shared.Movement.CharacterPose | MS | R15 joint C0 offsets: stance/lean/pitch/arms (`compute`) and gait (`gait`, `advancePhase`, `writeLayered`) | — |
| `src/server/Services/TeamService.luau` | ServerScriptService.Server.Services.TeamService | MS (Service) | Teams, 15 cap / balance, RequestTeam remote + `RequestTeam()`, `SetAllowTeamSwitch()` | TeamConfig, Remotes, Signal |
| `src/server/Services/BotFillService.luau` | ServerScriptService.Server.Services.BotFillService | MS (Service) | Tops both sides up to TeamSize with bots during matches (`Count`, `IsActive`) | TeamConfig, MatchService (PhaseChanged), BotService, Loadouts |
| `src/server/Services/MapService.luau` | ServerScriptService.Server.Services.MapService | MS (Service) | Builds maps into workspace.Map, lighting, spawn choice | Maps/*, Signal |
| `src/server/Services/CharacterService.luau` | ServerScriptService.Server.Services.CharacterService | MS (Service) | Spawn/respawn, attributes, spawn protection | TeamService, MapService, MovementService, CharacterVisuals, CharacterPose |
| `src/server/Services/MovementService.luau` | ServerScriptService.Server.Services.MovementService | MS (Service) | Stance validation, hip height, server pose, lean/pitch attrs, speed check | MovementConfig, CharacterPose, Remotes |
| `src/server/Characters/CharacterVisuals.luau` | ServerScriptService.Server.Characters.CharacterVisuals | MS (helper) | Builds placeholder faction bodies from parts | TeamConfig |
| `src/server/Maps/MapKit.luau` | ServerScriptService.Server.Maps.MapKit | MS (helper) | Part/wedge/tube/plank/ramp/spawn helpers, surface veins and vistas for code-built maps | — |
| `src/shared/World/MeshLibrary.luau` | ReplicatedStorage.Shared.World.MeshLibrary | MS (helper) | Clones an imported MeshPart template for a named part (MeshConfig.Swaps) or falls back to a primitive; used by MapKit.part and client Backdrops | MeshConfig |
| `src/shared/Config/MeshConfig.luau` | ReplicatedStorage.Shared.Config.MeshConfig | MS (config) | Template folder + part-name → mesh template map | — |
| `src/client/Controllers/CameraController.luau` | StarterPlayerScripts.Client.Controllers.CameraController | MS (Controller) | Custom first-person camera + effects + public recoil/FOV/sensitivity API | CameraConfig, MovementConfig, Spring |
| `src/server/Maps/VesselHub.luau` | ServerScriptService.Server.Maps.VesselHub | MS (map) | Lobby: artery shell + ProvingGrounds course | MapKit, ProvingGrounds |
| `src/server/Maps/ProvingGrounds.luau` | ServerScriptService.Server.Maps.ProvingGrounds | MS (map) | Movement test course (`buildCourse` reused by VesselHub) | MapKit |

## Remotes (ReplicatedStorage.Remotes, created at runtime)
| Name | Kind | Direction | Payload | Validated by |
|---|---|---|---|---|
| StanceChanged | RemoteEvent | C→S, S→C | stance: string (S→C = correction) | MovementService (rate limit, slide speed) |
| LookUpdate | UnreliableRemoteEvent | C→S | pitch: number, lean: number, climbing: boolean? | MovementService (clamp, quantize, throttle) |
| RequestStrain | RemoteFunction | C→S | team, strainId → (ok, message) | ProfileService (level check) |
| DebugCommand | RemoteEvent | C→S | (command, arg) — Studio/place owner only | DebugService |
| VoteMap | RemoteEvent | C→S | stageId (lobby only) | MatchService |
| SaveSettings | RemoteEvent | C→S | { [settingId]: value } (≤1/s, sanitized) | ProfileService |
| RequestTeam | RemoteFunction | C→S | team: string → (ok, team) | TeamService (balance, 1/s limit) |
| MatchState | RemoteEvent | S→C | state table | — |
| Notify | RemoteEvent | S→C | kind, payload: StageStart {Index,Count,Title,Subtitle}, ObjectiveCaptured {Index,Name,Kind}, StageWon {Index,Title}, MatchEnd {Winner,Reason,Cinematic}, XP {Amount,Reason,Level,LeveledUp} (to one player) | — |

## Client APIs (for weapons/abilities/UI)
- `CameraController`: `GetLook()`, `GetLookCFrame()`, `IsFirstPerson()`, `AddRecoil(pitchDeg, yawDeg)` (persistent), `Kick(p, y, r)` (spring), `SetFovOverride(source, fov|nil)`, `SetSensitivityMultiplier(source, m|nil)`, `SetMouseUnlocked(source, bool)`.
- `MovementController`: `GetState()` → {Stance, IsSprinting, IsSliding, IsAirborne, IsMantling, IsVaulting, IsDiving, IsClimbing, Speed, Velocity, Lean}, `SetSpeedMultiplier(source, m|nil)`, `SetSprintBlocked(source, bool)`, `StateChanged` signal.
- `TouchControlsController`: `AddButton(name, {Label, Slot?, Small?, Hold?, Callback(began)})`, `SetButtonActive(name, bool)`, `IsTouch()`. Slots Fire/Aim/Reload/Grenade/Ability/Swap are reserved in TouchConfig for weapons.
- `MovementController:PressAction("Crouch"|"Prone"|"Sprint"|"LeanLeft"|"LeanRight", began)` for scripted/touch input.
- `SettingsController`: `Get(id)`, `Changed(id, value)`, `Toggle(open?)`. Ids in SettingsConfig; `AimSensitivity` is for the weapons system to apply while aiming.
- `CameraController`: also `SetBaseFov(fov)`, `SetBobScale(s)` (settings). `AmbienceController`: also `SetMotesEnabled(b)`, `SetPulseEnabled(b)`.
- `AmbienceController`: `GetHeartbeat()` → 0..1 lub-dub envelope of the host heartbeat (sync any pulsing VFX/UI to it)
- Pose ownership: `CharacterPoseController` writes C0 of Root, Waist, Neck, hips, knees, ankles, shoulders, elbows every frame. Weapon arm poses should use Motor6D.Transform or extend `CharacterPose` rather than also writing C0.

## Replicated attributes (contract between systems)
| On | Attribute | Type | Set by | Meaning |
|---|---|---|---|---|
| Player | Team | string | TeamService | "Immune" or "Pathogen" |
| Character | Team | string | CharacterService | Faction of this body |
| Character | Stance | string | MovementService | Stand / Crouch / Prone / Slide |
| Character | Lean | number | MovementService | -1..1 |
| Character | LookPitch | number | MovementService | radians, + up |
| Character | Climbing | boolean | MovementService (from LookUpdate) | on a Climbable vine; cosmetic pose only, cleared 0.6 s after updates stop |
| Character | SpawnProtected | bool | CharacterService | Combat must ignore damage while true |
| Player | Level, XP, XPToNext | number | ProfileService | Progression (UI) |
| Player | StrainImmune, StrainPathogen | string | ProfileService | Selected cosmetic strain per faction |
| Player | Setting_<Id>, SettingsLoaded | number/bool | ProfileService | Saved player settings (SettingsConfig ids) |
| Player | DebugAdmin | bool | DebugService | May use the F4 debug panel |
| Player | Challenges | string (JSON) | ProfileService | Today's challenges: [{Id, Text, Goal, Progress, Done, Xp}] |
| Humanoid | BaseHipHeight | number | CharacterService | HipHeight before stance offsets |
| Motor6D | BaseC0 | CFrame | CharacterPose.tagBase | Original joint C0 for the pose layer |

Spawns and teleports go through `CharacterService:Place` (RequestStreamAroundAsync first, then pivot, MarkTeleport, `PlacedAt` attribute for the client hold). Workspace.FallenPartsDestroyHeight = −1000.
**Persistent lobby**: MapService builds the lobby map once into workspace.Lobby at `GameConfig.LobbyOffset` (0, 0, 9000); it stays during matches. Player attribute `Deployed` (false on join and at every lobby phase) decides where CharacterService spawns a player (stage vs lobby); RespawnAll only moves deployed players; lobby kills don't count. In the lobby phase workspace.Map is empty (MapName = lobby map) and MapService:GetCurrent() returns the lobby.
Camera follows the body: head bob uses the local gait phase from CharacterPoseController:GetLocalGait() (dips on footfalls), plus momentum pitch/roll and idle breathing (CameraConfig.FollowGait, AccelPitch, AccelRoll, TurnRoll, IdleBreath).
Rounded edges: `MapKit.rounded` (box with rounded top + vertical edges, ≤15 primitives) replaces sharp blocks in the lobby course, Brain arena, Nose flakes, Nostril ribs and Lung plugs. Use it for anything players see up close.
Lobby: 45 s (30 s in Studio quick test) with a physical vote area (LobbyVoteService, VesselHub `VoteArea` at (150, 0, −95)).
Stage list: `GameConfig.Stages` = Invasion campaign (Nose → Nostril → Lungs; missing modules are skipped), `GameConfig.ArenaStages` = extra maps for single-map modes (Skin, Brain). Map vote offers both.
Map data may return `Look = "<LookConfig id>"`; MapService clears `workspace.Terrain` on every load.

Match state: attributes on `ReplicatedStorage.Match` (NextMode, VoteOptions ["Skin,Nose,Brain" or ""], Votes_<stageId>, Phase, PhaseEndsAt [server time], Mode, ScoreImmune, ScorePathogen, ScoreTarget, Wave, WaveCount, HostVitality, HostVitalityMax, BotsRemaining, StageIndex, StageCount, StageId, StageTitle, StageSubtitle, Attackers, Defenders, Winner, KillsImmune, KillsPathogen, WaitingForPlayers) and per objective on `ReplicatedStorage.Match.Objectives.<n>` (Id, Name, Kind, Order, Position, Radius, Progress, Contested, Captured, Active, Attackers, Defenders, Health, MaxHealth; Domination points: Kind="Control", Owner, Progress -1..1).
Map tags/attributes: `workspace.Map` attributes `MapName` (current map module) and `Focus` (Vector3 of the first objective or control point, for the intro flyover), both set by MapService:Load. CollectionService tags `Climbable` (MapKit.climbVine; contextual climb), `Sway` (SwayAngle, SwaySpeed), `Pulse` (PulseScale, PulseSpeed, PulseSync = follow the heartbeat), `Flow` (FlowDistance, FlowSpeed); floor attribute `SpeedMultiplier`. Never tag colliding parts with Sway/Flow.
Objective cores: the core's visual part has attribute `ObjectiveCore = true`; weapons should call `ObjectiveService:DamageCore(player, amount)` when hitting it.

Character visuals: all parts under `Character.FactionBody` are CanQuery=false; raycast hits land on the real R15 parts (Head = headshot).

## Tooling: Claude in Studio
Studio's built-in MCP server lets Claude (desktop app, and project threads linked to Risto's PC) playtest and inspect the place. Connected and verified 2026-12-17. Setup and the Rojo rule (never edit synced scripts in Studio): docs/STUDIO_MCP.md, D30.

## Asset dependencies
No external assets yet. Everything visual is built from primitives in code.
Needed later (Risto to create/upload; never invent IDs):
- Animations (paste ids into `AnimationConfig.Slots`; each fills its state immediately; full list and how-to in docs/ANIMATION.md): Idle, Walk/Run/Crouch F/B/L/R, Sprint, CrouchIdle, ProneIdle, ProneCrawl, Slide, Jump, Fall, Climb, Mantle, Vault, Dive, LandHard; per-weapon hold/reload/inspect, hit react, death (weapons thread).
- Sounds: footsteps per surface, slide, land, every weapon fire/reload/impact, hit marker, headshot ping, kill confirm, UI, ambience beds. **docs/SOUNDS.md** lists every slot, its file and Creator Store search terms.
- Meshes: 9 generated organic meshes in `assets/meshes/*.glb` (tools/meshes/generate_meshes.py). Risto imports them into `ReplicatedStorage.Assets.Meshes` (docs/MESHES.md); `MeshConfig.Swaps` + `Shared/World/MeshLibrary` then swap named map/backdrop parts automatically. Faction body meshes (VirusCapsid, Leukocyte, Bacterium) are generated but wiring them is the weapons thread's call (CharacterVisuals). Weapon models still optional.
- Foundation sounds: every hook is wired; paste ids into `src/shared/Config/SoundConfig.luau` (FootstepTissue/Mucus/Hard, Land, SlideLoop, Mantle, StageStart, ObjectiveCaptured/Lost, WaveCleared, Victory, Defeat, XpGain, LevelUp, UIClick, HeartbeatThump, Flatline). Floor parts may set attribute `Surface` = Tissue/Mucus/Hard.

## Outstanding tasks
See `TASKS.md` (ordered). As of the first overnight session every [F] item through Phase 7 is done except:
- First Studio playtest + tuning pass (see `docs/PLAYTEST.md`) — nothing has run in Studio yet.
- Audio pass (blocked on real sound assets).
- Performance pass with 16+ players (needs a live server test).

## Cross-area edits
- 2026-12-17 15v15 thread: `src/shared/Weapons/CombatConfig.luau` `Bots.FillInStudio` 3 → 0 (BotFillService now fills both sides to 15; the old Studio fill would double up).
- 2026-12-17 foundation: `src/client/Weapons/WeaponController.luau` blocks firing while climbing or diving and ADS while climbing (reads MovementController `IsClimbing` / `IsDiving`). Two-line change; weapons thread may restyle it.

## Known issues / limitations
- Fixed 2026-12-17 (first Rojo playtest, D31): every match crashed back to the lobby countdown (`LookConfig.Base` wrote `Lighting.Technology`, which scripts may not set; looks now set properties under pcall), and MovementController hung waiting for `PlayerScripts.PlayerModule` (the place uses the InputAction player scripts, PlayerModule lives in `StarterPlayer`), so the stock humanoid walked with AutoRotate and the camera turn-roll shook. Move input: legacy controls → `MoveAction` InputAction → built-in WASD/arrows/left stick. Touch move uses the PlayerModule thumbstick when one is found.
- 15 v 15 needs the place's Max Players set to 30 (Studio: Game Settings > Places). 28 fill bots have not been load-tested on a live server; tune `TeamConfig.MaxFillBots` / `CombatConfig.Bots.TickRate` if server frame time suffers. Ideas backlog: docs/FUTURE_IMPROVEMENTS.md (all threads append).
- Not yet play-tested in Studio (no Studio in the build environment); code passes `luau-lsp analyze` with Roblox types. First test pass should tune MovementConfig / CameraConfig and the pose angles in CharacterPose.
- Rigs: the pose layer drives Motor6D rigs (C0) and Avatar Joint Upgrade rigs (AnimationConstraint.Transform), see D24; client_boot tests both (`RIG=aju`). Weapons-area `HitReactionController` still looks for Motor6D Waist/Neck only, so hit flinches are off on AJU rigs until it uses `CharacterPose.findJoint`.
- Locomotion is fully procedural (stock Animate removed); gait angles are untested guesses to tune in the first playtest (AnimationConfig.Procedural). Real animations are an asset dependency and replace the gait once every locomotion slot is filled.
- Foundation smoke test: `lune run tools/smoke/foundation.luau <place.rbxl>` (configs load, pose/gait math finite, settings sanitize, challenges, remotes registry). Server boot simulation: `lune run tools/smoke/server_boot.luau <place.rbxl> 150 skip` runs the real server bootstrap and cycles every mode (all cycle; remaining errors are Lune limits listed in the file). Client boot simulation: `lune run tools/smoke/client_boot.luau <place.rbxl>` boots all 24 controllers against fake services and plays a scripted match (checks HUD, breach tunnel, intro flyover, host-defeat cinematic; expected failed=0, remaining errors are Lune limits listed in the file). Map smoke test: `lune run tools/smoke/maps.luau <place.rbxl>` builds every map outside Studio (all five build cleanly). Map geometry has CanTouch = false by default (no Touched use anywhere).
- Terrain stages: `lune run tools/smoke/maps.luau place.rbxl heightmap.json` (fake Terrain stores voxels, Lua noise) then `python3 tools/maps/render_terrain.py heightmap.json out.png` renders the top walkable surface. server_boot shims Terrain methods (writes dropped). Nostril terrain takes ~2.7 s in Lune; expect ~1 s on a Roblox server (`--!native`).
- Map diagrams (docs/MAPS.md): `lune run tools/maps/export.luau place.rbxl > maps.json`, then `python3 tools/maps/render.py maps.json outdir` (Pillow; labels in `tools/maps/ann.json`). Re-render after any stage geometry change.
- Faction bodies are larger than the R15 hitbox (visual blob vs. hit parts). Revisit when real models exist.
- Stock ladder/truss climbing stays disabled (conflicts with mantle); contextual climbing on `Climbable` parts replaces it.
- Profiles save only when DataStores are reachable. In Studio enable Game Settings → Security → "Enable Studio Access to API Services" to test saving.

## Weapons & combat (maintained by the weapons thread)
Full design + balance tables: `docs/WEAPONS.md`.

### Systems
| System | Status | Files |
|---|---|---|
| Weapon data + registry (28 weapons, both factions; 10 primaries + 3 sidearms + grenade per faction; see docs/WEAPONS.md class table) | Done | `src/shared/Weapons/Definitions/**`, `WeaponRegistry`, `WeaponTypes` |
| Shared ballistics (seeded spread, projectile step, hit zones) | Done | `src/shared/Weapons/Ballistics.luau` |
| Placeholder weapon models from parts | Done | `src/shared/Weapons/ModelBuilder.luau` |
| Server weapon authority (ammo, reload, equip, fire rate, spread floor) | Done | `src/server/Combat/WeaponService.luau` |
| Hit validation + lag compensation (rewind-lite) | Done | `HitValidation.luau`, `PositionHistoryService.luau` |
| Damage, death, kill credit, assists, kill feed | Done | `DamageService.luau` |
| Status effects (Infected, ViralLoad, Spored, Corroded, Opsonized, Mutated, Boosted) | Done | `StatusService.luau`, `Shared/Weapons/StatusEffects.luau` |
| Server projectiles (launchers, cannons, grenades, split bomblets) | Done | `ProjectileService.luau` |
| Lingering zones (toxic cloud, acid pool, hazes) | Done | `ZoneService.luau` |
| Abilities (Healing Capsule, Antibody Shield, Immune Boost / Mutation, Infectious Trap, Replication Decoy) | Done | `AbilityService.luau`, `Shared/Weapons/Abilities.luau` |
| Client weapons (input, prediction, ADS, recoil, sprint-to-fire, speed multipliers) | Done | `src/client/Weapons/WeaponController.luau` |
| First-person viewmodel from parts (sway, bob, kick, reload/equip/inspect curves, sprint/slide/airborne/landing blending, wall retract) | Done | `src/client/Weapons/Viewmodel.luau` |
| Combat VFX (tracers, flashes, impacts, explosions, zones, projectile copies, reveal outlines) | Done | `CombatFx.luau`, `CombatFxController.luau` |
| Per-weapon VFX styles + team elimination effects (Pathogen capsid burst, Immune cell lysis) | Done | `VfxProfiles.luau`, `CombatFx.shot/explosionFor/elimination` |
| Combat HUD (health, ammo, crosshair, hitmarkers, kill feed, damage indicators, scope, statuses, unlock toasts, death recap) | Done | `CombatHudController.luau` |
| Class/loadout menu (key B, or tap the always-visible CLASS chip; one card per role: Assault, Tank, Medic, Recon/Sniper, Engineer, Flanker, Specialist, Demolition; Tank and Recon pick a primary; chip pulses while dead) + Armory tab (weapon finishes) | Done | `LoadoutMenuController.luau`, `WeaponService` RequestLoadout, `ArmoryService` RequestWeaponSkin |
| Weapon finishes (skins) + per-weapon kill/headshot stats, saved in the profile | Done | `Shared/Weapons/WeaponSkins.luau`, `src/server/Combat/ArmoryService.luau` |
| Ammo resupply stations (tag/attribute "AmmoResupply") + ammo drops on every soldier death | Done | `ResupplyService.luau` |
| Combat bots (pathfinding, LOS targeting, every class's real primary incl. launchers/cannons with ballistic aim, grenade throws; 3 enemy bots in Studio) | Done | `BotService.luau` |
| Training dummies (Studio only) | Done | `TrainingDummyService.luau` |
| Spectate-the-killer death cam (over the killer's shoulder until respawn; Stage phase only) | Done | `src/shared/Weapons/Achievements.luau` | MS (data) | Achievement list, kill-category counters, which counters are profile stats | — |
| `src/server/Combat/AchievementService.luau` | MS (Service) | Bump(player, counter, n) combat counters (mirrored to daily challenges), unlocks achievements, GetCareer | ProfileService, DamageService, MatchService |
| `src/client/Weapons/EnemyOutlineController.luau` | MS (Controller) | Accessibility enemy outline (setting EnemyOutline), 4 Hz | SettingsController, CombatFx |
| `src/client/Weapons/GrenadeWarning.luau` | MS (helper) | Grenade danger markers, updated each frame by CombatFxController | — |
| `src/shared/Weapons/Medals.luau` | MS (data) | Medal list, chain window, long-shot distance, streak thresholds | — |
| `src/server/Combat/MedalService.luau` | MS (Service) | Awards medals from KillCredited/Killed, XP via ProfileService, `Streak` attribute, ResetMatch() | DamageService, ProfileService, MatchService |
| `src/client/Weapons/DamageNumbers.luau` | MS (helper) | Weapon inspect (H): keyframed poses per family: rifles show both sides, heavies heft and tilt, pistols spin, snipers tilt along the scope | Done | `Viewmodel.luau` (`INSPECT_POSES`) |
| Kill medals: Double/Triple/Outbreak chains (4 s), 5/10/15 streaks, Revenge, Shutdown (5+ streak), Long Shot (120+ studs), Backstab, First Infection; XP each; HUD medal stack under the kill notice; player attribute `Streak` | Done | `Shared/Weapons/Medals.luau`, `Combat/MedalService.luau`, `CombatHudController.showMedal` |
| Crosshair customization (settings: color White/Green/Cyan/Yellow/Magenta, size 0.5–2×, opacity, center dot) | Done | `CombatHudController` (readCrosshairSettings/applyCrosshairStyle), `SettingsConfig` |
| High-contrast enemy outline (setting, off by default): yellow outline on the nearest 16 enemies within 250 studs, never through walls, skips bodies with a reveal/buff highlight | Done | `EnemyOutlineController`, `CombatConfig.Feedback.EnemyOutline` |
| Grenade danger markers: live thrown grenades whose blast can reach you get a pulsing "!" marker (on the grenade, or pinned to the screen edge), ring fills as the fuse runs out | Done | `client/Weapons/GrenadeWarning.luau` (helper), `CombatFxController` |
| Floating damage numbers at hit points when the DamageNumbers setting is on | SettingsController |
| `src/shared/Weapons/Melee.luau` | MS (data) | Quick-melee definitions per faction | — |
| `src/server/Combat/MeleeService.luau` | MS (Service) | Validates MeleeAttack, picks the target, Strike() for bots, IsLocked() fire lockout | CombatUtil, DamageService |
| `src/client/Weapons/HitReactionController.luau` | MS (Controller) | Plays HitReaction broadcasts as Waist/Neck flinches within 180 studs; stagger camera jolt for the local victim | CombatConfig, CameraController |
| `src/client/Weapons/DeathCamController.luau` |
| Faction ultimates with a killstreak-style charge meter (Cytokine Storm / Outbreak), key X | Done | `Shared/Weapons/Ultimates.luau`, `UltimateService.luau`, HUD meter |
| Infection mode (patient zero, the fallen turn Pathogen, survivors win on time; solo uses Pathogen bots) | Done | `src/server/Modes/InfectionService.luau`, `MatchService.runInfection` |
| Floating damage numbers (setting "Floating damage numbers", off by default; nearby hits merge, gold headshots, red kills) | Done | `client/Weapons/DamageNumbers.luau` (helper), `CombatHudController` |
| Bots use their class ability (after ~8 s, then 1.5× the player cooldown; heals only when hurt) and the faction ultimate (after ~110 s alive, target within 25 studs) | Done | `AbilityService:UseForBot`, `UltimateService:UseForBot`, `BotService.useAbilities`, `CombatConfig.Bots` |
| Quick melee per faction (Membrane Bash / Spike Lunge): T / R3 / touch MELEE, 55 dmg, 100 from behind, 0.9 s cooldown, 0.45 s fire lockout; server picks the target (cone + range + LOS); bots melee at point blank | Done | `Shared/Weapons/Melee.luau`, `Combat/MeleeService.luau`, `WeaponController`, `CombatFx.melee` |
| Hit reactions: every hit broadcasts a torso/head flinch (Waist/Neck `.Transform`, stacks with the pose layer's C0); a single hit ≥ 45 staggers (Staggered status: 0.45 s slow, then 2.5 s immunity) with a camera jolt for the victim | Done | `DamageService.hitReaction`, `HitReactionController`, `CombatConfig.HitReactions` |
| Achievements (17 lifetime goals, XP rewards, saved in profile `Achievements`/`Counters`) + CAREER view (lifetime stats, top weapons, achievement progress) in the class menu | Done | `Shared/Weapons/Achievements.luau`, `Combat/AchievementService.luau`, `LoadoutMenuController` |
| Per-class faction bodies (16 silhouettes: 8 immune cells, 8 pathogens) with animated flagella/pseudopods | Done | `src/server/Characters/{CharacterVisuals,BodyKit,ImmuneBodies,PathogenBodies}.luau`, `src/client/Characters/BodyMotionController.luau` |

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
| `src/shared/Weapons/Loadouts.luau` | MS (data) | Default + per-class loadouts, `Roles`, `ClassRoles`, `RoleTitles`, `classesByRole(faction)`, `PrimaryOptions`, `primaryOptions()`, `withPrimary()`, `OptionLabels` | — |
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
| `src/client/Weapons/WeaponController.luau` | MS (Controller) | Input (keyboard, gamepad, touch buttons via TouchControlsController), client prediction, firing, ADS, recoil, HUD state API | CameraController, MovementController, Viewmodel, CombatFx, CombatFxController |
| `src/client/Weapons/Viewmodel.luau` | MS (helper) | First-person weapon + arms, procedural animation layers | ModelBuilder, Spring |
| `src/client/Weapons/CombatFx.luau` | MS (helper) | Cosmetic effects built from parts/default particles; styled `shot`, `explosionFor`, `elimination` | WeaponRegistry, VfxProfiles |
| `src/shared/Weapons/VfxProfiles.luau` | MS (data) | Per-weapon VFX style names (muzzle, tracer, impact, explosion, tracerEvery) | — |
| `src/client/Weapons/CombatFxController.luau` | MS (Controller) | Replicated shots/projectiles/explosions/zones, reveal highlights, projectile prediction | CombatFx, Ballistics |
| `src/client/Weapons/CombatHudController.luau` | MS (Controller) | ScreenGui "CombatHud" (bottom corners, center, top-right; top-center left free for MatchHud) | WeaponController |
| `src/client/Weapons/LoadoutMenuController.luau` | MS (Controller) | ScreenGui "LoadoutMenu" (B / D-pad up / CLASS chip): role-ordered class cards + Armory (weapon finishes); ScreenGui "ClassChip" HUD chip | Loadouts, WeaponSkins, CameraController |
| `src/server/Combat/AbilityService.luau` | MS (Service) | Validates ability use + cooldowns, runs heal/shield/boost/trap/decoy | DamageService, StatusService, ProjectileService |
| `src/server/Combat/ResupplyService.luau` | MS (Service) | Refills reserve ammo + grenades near tagged stations (15 s cooldown); death ammo drops (35% reserve) | WeaponService |
| `src/server/Combat/BotService.luau` | MS (Service) | NPC soldiers: Spawn(team, cf?, class?, respawn?, tier?)/DespawnAll/SetGoal/SetDefaultTier/Count, BotKilled signal; tiers Recruit/Regular/Veteran/Elite | DamageService, StatusService, ProjectileService, MapService (optional), CharacterVisuals (optional) |
| `src/server/Combat/ArmoryService.luau` | MS (Service) | Weapon finish selection (RequestWeaponSkin), per-weapon stats (kills/headshots from `DamageService.KillCredited`, shots/hits from WeaponService `RecordShot`), mastery unlock toasts | ProfileService, WeaponService, WeaponSkins |
| `src/shared/Weapons/WeaponSkins.luau` | MS (data) | Weapon finishes + unlock rules (level / kills with weapon), `visual(def, skinId)` | Unlocks |
| `src/server/Characters/CharacterVisuals.luau` | MS (helper) | apply(character, team, strain?, class?): strips avatar, hides torso/head, builds the class body (idempotent) | BodyKit, ImmuneBodies, PathogenBodies, TeamConfig, CosmeticsConfig |
| `src/server/Characters/BodyKit.luau` | MS (helper) | Visual-only part helpers (ball/box/cyl/rod/wedge) + `wiggleChain` (Motor6Ds tagged CW_Wiggle) | — |
| `src/server/Characters/ImmuneBodies.luau` | MS (helper) | 8 Immune class bodies | BodyKit |
| `src/server/Characters/PathogenBodies.luau` | MS (helper) | 8 Pathogen class bodies | BodyKit |
| `src/client/Characters/BodyMotionController.luau` | MS (Controller) | Animates CW_Wiggle motors (.Transform sine wave) within 160 studs | — |
| `src/server/Modes/InfectionService.luau` | MS (Service) | Infection mode: Run(mapData, timeLimit) -> winner, Stop() | TeamService, CharacterService, DamageService, BotService |
| `src/shared/Weapons/Ultimates.luau` | MS (data) | Faction ultimates + charge rules | — |
| `src/server/Combat/UltimateService.luau` | MS (Service) | UltCharge meter (damage/kills/assists/passive), validates + runs ultimates | DamageService, StatusService, ProjectileService, ZoneService, MatchService |
| `src/client/Weapons/DeathCamController.luau` | MS (Controller) | Death cam: follows `killerModel` from the "death" feedback via a render step after the camera | CombatConfig |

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
| RequestLoadout | RemoteFunction | C→S | className, primary? → (ok, message) | WeaponService (1/s, faction class list, primary must be in Loadouts.primaryOptions, SetLoadout validation) |
| RequestWeaponSkin | RemoteFunction | C→S | (weaponId, skinId) → (ok, message) | ArmoryService (faction match, level/kill unlock, profile loaded) |
| MeleeAttack | RemoteEvent | C→S / S→all | C→S: (aim unit Vector3) · S→all: (attackerModel, meleeId, hitPosition?) | MeleeService (rate limit, cooldown, alive, cone, range, LOS) |
| HitReaction | UnreliableRemoteEvent | S→all | (victim: Model, strength, direction: Vector3, zone?, staggered) — ≤ 10 Hz per victim | DamageService |
| GetCareer | RemoteFunction | C→S | () -> { stats, counters, achievements, weapons } or nil | AchievementService (rate limited) |
| UltimateUse | RemoteEvent | C→S / S→all | C→S: () · S→all: (ultId, position, userCharacter) | UltimateService (rate limit, alive, charge = 100) |
| AbilityUse | RemoteEvent | C→S | abilityId | AbilityService (rate limit, loadout match, faction, cooldown) |

### Attributes (weapons)
| On | Attribute | Set by | Meaning |
|---|---|---|---|
| Player | Kills / Deaths / Assists | DamageService | Scoreboard stats |
| Player | Skin_<weaponId> / WKills_<weaponId> | ArmoryService | Equipped finish id (nil = Standard) / lifetime kills with that weapon |
| Player | Streak | MedalService | Kills since last death (reset on death and match end) |
| Player | UltCharge | UltimateService | Ultimate meter 0..100 (kept through death, reset on team change / match end) |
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
| Player | ClassPrimary | WeaponService | Primary picked for that class (Tank/Recon options; cleared on team change) |
| Character | PathogenType | WeaponService | From Loadouts.ClassTags (Bacterium/Toxic/Armored = "Bacteria"); Antibiotic bonus |
| Any part | Hitzone | (optional, rigs) | Override "Head"/"Body"/"Limb" |
| Any part | ObjectiveCore | ObjectiveService | Weapon hits/explosions call ObjectiveService:DamageCore |
| Any BasePart | AmmoResupply (attr or CollectionService tag), optional Team | Maps | Ammo station for ResupplyService |
| Character | Reloading | WeaponService | True while reloading (third-person reload gesture) |
| CombatObjects child | Health / Team | AbilityService | Destructible barrier/trap; bullets + explosions damage it |

Workspace folders (weapons): `CombatNPCs` (damageable NPCs: dummies, decoys), `CombatObjects` (barriers, traps),
`CombatFx` (server cosmetic parts, excluded from raycasts), `ClientFx` (client-local effects).

### Tests (weapons)
`lune run tools/smoke/weapons.luau build/place.rbxl` (after `rojo build -o build/place.rbxl`): loads every weapon definition, checks loadouts/abilities/unlock levels/VFX profiles, builds all 20 weapons with every finish, checks seeded spread + damage falloff, and builds all 16 class bodies (non-queryable parts, ≤ 90 parts each). Passing on main.

### Cross-area edits (weapons thread)
- `Shared/Config/TouchConfig.luau`: added slots `Ultimate` (0.54, 0.72) and `Melee` (0.54, 0.60) for the ULT and MELEE touch buttons.
- `SettingsConfig`: toggles `DamageNumbers` and `EnemyOutline` (both default off), crosshair rows `CrosshairColor`/`CrosshairSize`/`CrosshairOpacity`/`CrosshairDot`, and a generic optional `Choices` field (slider shown as named choices in `display`). `SettingsController`: the settings list is now a ScrollingFrame and the panel grows to 85% height (max 640) so all rows fit.
- `DebugService`/`DebugController` (F4 panel): COMBAT section (refill ammo, full ultimate, reset ability cooldown, spawn 1 enemy close, bot tier Recruit/Regular/Veteran/Elite); the panel is now a ScrollingFrame so the longer list fits small screens.
- `ProfileService`: profile fields `Counters` and `Achievements` (defaults + type). `ChallengeConfig`: 5 combat dailies (Headshots, DamageDealt, UltimatesUsed, Kills_Sniper, Kills_Shotgun); AchievementService feeds them through `ProfileService:Progress` (damage batched every 2 s).
- Infection mode wiring: `MatchService.runInfection` + branch in `runMatch`, `GameConfig.Infection` + "Infection" appended to `ModeRotation`, and a generic `Notify "Banner"` handler in `HudController` ({ Title, Subtitle?, Color?, Duration? }).
- **Ownership change (agreed with foundation, 2026-12-17):** `src/server/Characters/*` (CharacterVisuals, BodyKit, ImmuneBodies, PathogenBodies) and `src/client/Characters/*` now belong to the weapons thread. CharacterService still calls `CharacterVisuals.apply` at spawn; WeaponService re-applies after a mid-life class change.
- `src/server/Services/ProfileService.luau`: added profile fields `WeaponSkins` and `WeaponStats` (defaults `{}`), owned by ArmoryService. Nothing else in ProfileService changed.
- `src/shared/Net/Remotes.luau`: weapons remotes, including `RequestWeaponSkin` (RemoteFunction).

### Asset dependencies (weapons)
- Sounds `MeleeSwing`, `MeleeHit`, `Medal` (SoundLibrary, ids empty).
All weapon models are code-built placeholders. Every `SoundLibrary` entry is empty until real sounds are chosen: fire per weapon class, reload/shell/bolt, explosion/splash, hitmarker/headshot/kill confirm, damage taken, ability cues. Optional later: weapon meshes (drop a model with Handle + Muzzle/Aim/LeftGrip attachments into ReplicatedStorage.Assets.Weapons.<WeaponId>), reload/inspect animations.
