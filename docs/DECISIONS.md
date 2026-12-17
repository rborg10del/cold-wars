# Decisions

Design and technical calls made while Risto was away. Each can be changed; say which one and why.

| # | Date | Decision | Why | How to change |
|---|---|---|---|---|
| D1 | 2026-12-17 | **Rojo + Rokit** toolchain, `src/{server,client,shared}` layout | Real version control, many threads can work in parallel | — |
| D2 | 2026-12-17 | **Auto-loaded Service/Controller modules** with Init/Start lifecycle, two bootstrap scripts total | Parallel threads add systems without editing a central file; one startup order | `Shared/Util/Loader` |
| D3 | 2026-12-17 | **All remotes created by `Shared/Net/Remotes`** in `ReplicatedStorage.Remotes` | No "Studio must already contain X" setup; one list of every remote | `Remotes.Names` |
| D4 | 2026-12-17 | **Hybrid camera** (brief item 1): local player always first-person; others see full third-person bodies. A debug third-person toggle (V) exists for testing animations | Immersive gunplay + recognizable faction models | `Config/CameraConfig` |
| D5 | 2026-12-17 | `Players.CharacterAutoLoads = false`; server spawns characters after team assignment | Team-correct spawns, spawn protection, stage control | `default.project.json` |
| D6 | 2026-12-17 | Final stage = **The Brain** (Option A) | Neurons as power lines give strong verticality/landmarks; lungs overlap too much with the Nose stage visually | TASKS Phase 5 |
| D7 | 2026-12-17 | **Objective structure per stage**: ordered objectives — Stage 1 = capture Hair Follicle (A) then destroy Basement Membrane Node (B core). Capturing moves both teams' spawns and adds 90 s | Gives each stage a push-and-breach rhythm like attack/defend modes | `SkinStage.luau` objectives, `GameConfig` capture/core values |
| D8 | 2026-12-17 | **Pathogens always attack**, Immune always defends; stage timer expiry = defenders win the whole match | Matches the invasion fantasy; side-swapping rounds can come later | `GameConfig.AttackingTeam` |
| D9 | 2026-12-17 | Match state replicated as **attributes** on `ReplicatedStorage.Match` instead of remotes | Late joiners get state for free, no remote spam | MatchService |
| D10 | 2026-12-17 | Minimal match HUD built before Phase 5 maps | Nothing in the stage flow is testable without seeing timer/objectives | TASKS order |
| W1 | 2026-12-17 | **Data-driven weapons**: one ModuleScript per weapon under `Shared/Weapons/Definitions`, validated by `WeaponRegistry` | Balance changes are number edits; server and client read identical stats | Edit the definition file |
| W2 | 2026-12-17 | **Hitscan bullets, simulated projectiles for launchers/cannons/grenades** | Hitscan is precise and cheap to validate; projectiles where travel time is the identity | `kind` field per weapon |
| W3 | 2026-12-17 | **Client claims hits, server validates with seeded spread + "rewind-lite"** (claim must fit the target's current or any recorded position in the last ping×2+0.1 s, max 0.35 s) | Responsive hit-reg at real pings without trusting damage; simpler than full timestamped rewind | `CombatConfig.Validation` |
| W4 | 2026-12-17 | **Recoil moves real aim** (CameraController:AddRecoil) with ~70% automatic recovery | Skill-based recoil control like modern shooters, not just screen shake | `recoil` per weapon, `applyRecoil` in WeaponController |
| W5 | 2026-12-17 | **Faction weapons mirror TTK bands but differ in shape**: Immune = burst/precision/team utility; Pathogen = DoT, slows, area denial | Keeps factions fair while distinct (brief §6–7) | `docs/WEAPONS.md` §3 |
| W6 | 2026-12-17 | Loadout = Primary + Secondary + Grenade (2 per life) + Ability; class presets in `Loadouts.Classes` | Matches brief classes without a class UI yet | `Shared/Weapons/Loadouts.luau` |
| W7 | 2026-12-17 | Firing ends your own spawn protection | Standard anti spawn-camping rule | `WeaponService.endSpawnProtection` |
| W8 | 2026-12-17 | Ability key **F** (Q/E are lean), inspect **H**, grenade **G** | Avoid clashing with movement binds | `WeaponController.bindInput` |
| W9 | 2026-12-17 | Status effects as server-replicated character attributes (`Status_<Kind>`, `StatusSpeedMultiplier`, `DamageTakenMultiplier`, `RevealedTo`) | Any system/HUD can read them without new remotes | `Shared/Weapons/StatusEffects.luau` |
| W10 | 2026-12-17 | **Classes unlock by level** (Rifleman/Influenza at 1 … Heavy/Mutant at 12); weapons themselves are not stat-upgraded; everything unlocked in Studio | Progression without pay-to-win or power creep | `Shared/Weapons/Unlocks.luau` |
| D11 | 2026-12-17 | **Mode rotation** Invasion → Domination → Invasion → Elimination; non-Invasion modes pick a random stage map with symmetric end-to-end spawns | Replayability without diluting the main mode | `GameConfig.ModeRotation` |
| W11 | 2026-12-17 | **Server combat bots** (hitscan classes only, 0.8× damage, aim error grows with distance/target speed); 3 enemy bots auto-spawn in Studio | Lets one person test real fights; foundation for Survival waves | `CombatConfig.Bots` |
| W12 | 2026-12-17 | **Per-weapon VFX profiles** as data (`VfxProfiles`): each weapon names a muzzle/tracer/impact/explosion style; all built from parts, no asset IDs. Elimination: Pathogens burst their capsid (spikes + goo), Immune cells lyse (glass shards + nucleus lobes) | Faction identity readable at a glance; styles reusable by new weapons | `Shared/Weapons/VfxProfiles.luau`, `Client/Weapons/CombatFx.luau` |
| W13 | 2026-12-17 | **Bots use every class's real primary** (launchers/cannons aim at the feet with a ballistic arc solve) and throw their class grenade (2 per life, 35% chance every ~9 s at 14–45 studs). Bot projectiles scale by `Bots.DamageMultiplier` and credit kills to the bot model | Survival waves and Studio fill bots show the whole arsenal, not just rifles | `CombatConfig.Bots`, `ProjectileService:LaunchFromBot` |
