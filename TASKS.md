# TASKS — ordered roadmap

Take the first unchecked item. Check it off (and update `docs/PROJECT_STATE.md`) in the commit that finishes it.
Owner tags: [F] foundation thread, [W] weapons thread.

## Phase 1 — Architecture and multiplayer foundation
- [x] [F] Rojo project, bootstraps, Loader, Remotes module, docs
- [x] [F] Shared configs: teams, movement, camera, game/round
- [x] [F] Team assignment with auto-balance (Immune vs Pathogen)
- [x] [F] Spawning: manual character loading, team spawn points, spawn protection
- [x] [F] Placeholder faction character visuals built from parts (readable silhouettes)

## Phase 2 — Movement, camera, animation
- [x] [F] Hybrid camera: first-person local view, third-person bodies for others, camera bob/tilt/landing kick
- [x] [F] Movement controller: momentum accel/decel, sprint, crouch, slide, prone, jump + air control
- [x] [F] Mantle / vault over ledges
- [x] [F] Lean (Q/E) with replication to other players
- [x] [F] Server-side stance validation + hitbox changes (crouch/prone/slide)
- [x] [F] Procedural third-person pose (body pitch follows aim, stance lowering, lean tilt)
- [x] [F] Movement speed modifiers per equipped weapon (hook for [W])
- [x] [F] Animation system: AnimationController module that blends layered tracks once real animations exist

## Phase 3 — Weapons and combat
- [x] [W] Weapon framework: shared weapon definitions, client fire/ADS/recoil/sway, server validation
- [x] [W] Hitscan + projectile systems with server hit validation and lag compensation
- [x] [W] Health, damage, death, kill credit
- [x] [W] Immune starter arsenal: Vaccine AR, Antibody Shotgun, WBC Sniper, Vitamin C Grenade
- [x] [W] Pathogen starter arsenal: Infection AR, Bacterial Shotgun, Viral Sniper, Toxic Grenade
- [x] [W] Hit markers, headshots, kill feed, damage indicators
- [x] [W] Heavy weapons: Antibody MG, Spore MG, Antibiotic/Acid/Replication launchers, cannons
- [x] [W] Extra weapons: Cytokine SMG, Flagellum SMG, Interferon Pistol, Toxin Burst Pistol; status effects; Studio training dummies
- [x] [W] AbilityService + 6 abilities (Healing Capsule, Antibody Shield, Immune Boost / Mutation, Infectious Trap, Replication Decoy)
- [x] [W] Loadout/class selection menu (uses Loadouts.Classes + WeaponService:SetLoadout)
- [x] [W] Third-person weapon polish: aim pose layer hook, muzzle flash on world model, reload gesture (Reloading attribute), hit flash, faction death burst, aim punch
- [x] [W] Weapon pickups / resupply stations (WeaponService:RefillAmmo)
- [x] [W] Combat bots (BotService) for solo testing and Survival waves
- [x] [W] Per-weapon VFX styles + team elimination effects (VfxProfiles)
- [x] [W] Bots fire launchers/cannons and throw grenades
- [x] [W] Weapon skins: part-built colour/material variants per weapon, unlocked by level, picked in the loadout menu
- [x] [W] Per-weapon stats (kills, headshots, hitscan shots/hits) saved in the profile
- [x] [W] Bot difficulty tiers (Survival waves scale reaction/aim; elite bots on late waves)
- [x] [W] Combat perf pass: O(1) client FX budget, per-frame shared target list, cheaper resupply scan
- [x] [W] 20th weapon: Complement DMR + Immune Dendritic class
- [x] [W] Death recap (killer, weapon, their HP left, who dealt what this life)
- [x] [W] Viewmodel wall retract (no gun poking through walls)
- [x] [W] Studio readout of server-rejected shots
- [x] [W] Ammo drops on death
- [x] [W] Detailed per-class faction bodies (16 silhouettes, animated flagella)
- [x] [W] Infection game mode
- [x] [W] Ultimate / killstreak system per faction
- [x] [W] Spectate-the-killer death cam
- [x] [W] Achievements, daily challenges, stats UI (dailies: foundation; combat dailies + achievements + CAREER view: weapons)
- [x] [W] Hit reactions (flinch, stagger on big hits)
- [ ] [W] Balance pass after first playtest (docs/WEAPONS.md §3)
- [x] [W] Quick melee per faction (backstabs, bots melee at point blank)
- [x] [W] Bots use their class ability and ultimate
- [x] [W] Combat debug commands in the F4 panel (refill, full ult, reset ability, close enemy, bot tier)
- [x] [W] Floating damage numbers (setting, off by default)
- [x] [W] Grenade danger markers (on-screen and edge-pinned)
- [ ] [W] Final-kill replay on match end (deferred: wait for a playtest of the foundation's match-end cinematic so the two don't fight over the camera)
- [x] [W] Colorblind-friendly enemy outline option
- [x] [W] Crosshair customization (color, size, opacity, dot)
- [x] [W] Kill medals (multi-kills, streaks, revenge, shutdown, long shot, backstab)
- [x] [W] Keyframed weapon inspect per family (rifle, heavy, pistol spin, sniper)
- [x] [W] Code-quality review pass across combat folders (deprecated RenderStepped → PreRender, melee remote in Init, cached melee lookup per shot, First Infection medal only in live stages)

## Phase 4 — First battlefield and objectives
- [x] [F] Round/stage state machine (Lobby → Stage 1 → 2 → 3 → End), timers, team scores
- [x] [F] Stage 1 "The Skin" map built from code at huge scale (pores as tunnels, follicles, sweat glands, capillaries, multiple lanes, verticality)
- [x] [F] Objective system: capture/breach points with progress, contested logic
- [x] [F] Stage transition: teleport teams, rebuild/stream next map

## Phase 5 — Stages two and three
- [x] [F] Stage 2 "The Nose": nasal hairs, mucus barriers, cilia, airflow tunnels
- [x] [F] Stage 3 "The Brain": neurons as power lines, synapses, central neural core objective
- [x] [F] Environmental life: pulsing tissue, flowing particles, moving cilia, electrical impulses

## Phase 6 — UI, audio, VFX, cinematics
- [x] [F] HUD: health, ammo, abilities, objective bar, stage indicator, timer, team score (faction-themed)
- [x] [F] Scoreboard and match-end screen
- [x] [F] Defeat cinematic: core destroyed → human character, X eyes, ragdoll, victory/defeat text
- [x] [W] Abilities framework (cooldowns validated on server) + first ability per faction (weapons thread took this over)
- [ ] [ ] Audio pass (needs real sound assets — see PROJECT_STATE asset list)

## Phase 7 — Progression, balance, polish
- [x] [F] DataStore profile: XP, levels, kills, wins
- [x] [W] Class selection (Neutrophil, Macrophage, T-cell / Influenza, Corona, Bacterium) — key B, see docs/WEAPONS.md §4
- [x] [F] Cosmetics: faction strains unlocked by level (weapon class unlocks: [W]) ([W] class unlocks by level done in Shared/Weapons/Unlocks; cosmetics open)
- [x] [F] Additional modes: Elimination, Domination (rotation in GameConfig.ModeRotation)
- [x] [F] Survival mode: Immune players vs waves of Pathogen bots
- [ ] Performance pass with 16+ players

## Phase 8 — First-run hardening and polish
- [x] [F] Integration audit: require paths vs Rojo tree, remotes created at server start, Init yields, deprecated APIs, CharacterAdded races
- [x] [F] Procedural locomotion: stance + gait layers on all bodies (players, bots, decoys); stock Animate removed so the default walk never shows
- [x] [F] Map visual polish: per-map ambience (camera motes, heartbeat light pulse, heartbeat veins); stage Lighting/Atmosphere/Bloom/ColorCorrection already per map
- [x] [F] Performance pass: map part counts measured (Lune smoke test), CanTouch off on map geometry, env tag attributes cached, remote ground probes at 20 Hz, all client/server loops throttled
- [x] [W] First-person viewmodel blending for sprint, slide, landing (weapons thread owns the viewmodel)
- [x] [F] Touch controls: movement buttons (sprint toggle, crouch/slide, prone, lean) + AddButton API
- [x] [W] Touch buttons for fire/aim/reload/grenade/ability/swap via TouchControlsController:AddButton (slots reserved in TouchConfig)
- [x] [F] Settings panel (sensitivity, ADS sensitivity, FOV, camera bob, particles, heartbeat pulse) saved in the profile
- [x] [W] Apply SettingsController:Get("AimSensitivity") as the ADS sensitivity multiplier

## Phase 9 — Foundation polish (foundation thread appends here)
- [x] [F] Title screen on join (orbit camera, DEPLOY), GameConfig.TitleScreen
- [x] [F] Compass strip with objective bearings
- [x] [F] Daily challenges with XP rewards (ProfileService:Progress keys; Survival waves count)
- [x] [F] Lobby map vote for single-map modes
- [x] [F] Foundation sound hooks wired (ids empty; paste into SoundConfig)
- [x] [F] Tutorial signs in the Proving Grounds
- [x] [F] Invasion route in the top HUD (SKIN ▸ NOSE ▸ BRAIN, current stage highlighted)
- [x] [F] Giant out-of-bounds vistas to sell body scale (Skin hairs, Brain gyri)
- [x] [F] F4 debug panel for play-testing (Studio / place owner)
- [x] [F] Server boot simulation in Lune (tools/smoke/server_boot.luau): all modes cycle
- [x] [F] Level-design depth pass: 3 lanes + flanks + chokes + defender high ground on every stage, overhead diagrams in docs/MAPS.md
- [x] [F] Stage-to-stage transition cinematics (breach tunnel into the next stage + intro flyover)
- [x] [F] Tactical dive and contextual climbing (weapon inspect shipped by the weapons thread)
- [x] [F] Replicate the climb state so other players see a climbing pose (arms reaching, alternating legs)
- [x] [F] Blood-vessel hub lobby world (The Artery: training course inside an artery)
- [x] [F] Client-side boot in the Lune simulator (tools/smoke/client_boot.luau)

## Phase 10 — Overhaul (docs/OVERHAUL_PLAN.md, in this order)
- [x] [F] Audit + action plan (docs/OVERHAUL_PLAN.md)
- [x] [F] Visual foundation: per-stage Look presets (lighting, fog, grading), terrain material palette
- [x] [F] Stage 2 THE NOSTRIL on Terrain (nasal cavity, five height bands, three routes per half); Invasion = Nose (outside) → Nostril → Lungs
- [x] [F] Stage 1 THE NOSE (outside) on Terrain: face skin, upper lip, philtrum valley, nostril caves
- [x] [F] Living backdrop system (client-only, breathing + heartbeat) and the Nose chamber
- [x] [F] Animation rewrite: LocomotionState + CharacterAnimator (directional procedural gait, momentum, hip/torso split, clip blend tree ready for ids)
- [x] [W] Class roles (Assault, Recon, Support, ...) in the class menu + always-visible CLASS chip; unique sidearm per role group (4 new pistols)
- [x] [W] Risto's roles: 8 per faction (Recon+Sniper merged, Specialist + Demolition added), Tank shotgun/LMG and Recon sniper/DMR options, medic rifles + team heal, Biofilm Wall
- [x] [F] Camera presentation pass: bob rides the gait phase (dips on footfalls), momentum pitch/roll, idle breathing (CameraConfig.FollowGait…)
- [x] [F] Lungs stage on Terrain + backdrop
- [x] [F] Brain/Skin rebuilt on Terrain for arena modes (Skin fully sculpted; Brain cortex + gyri sculpted, props rounded)
- [x] [F] Mesh pipeline: code-generated organic meshes (assets/meshes, tools/meshes) + automatic swap (MeshConfig/MeshLibrary); Risto imports per docs/MESHES.md. Weapon shells + wiring faction bodies left to the weapons thread
- [ ] [F] Audio pass (needs sound ids)
