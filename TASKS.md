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
- [ ] [F] Movement speed modifiers per equipped weapon (hook for [W])
- [ ] [F] Animation system: AnimationController module that blends layered tracks once real animations exist

## Phase 3 — Weapons and combat
- [ ] [W] Weapon framework: shared weapon definitions, client fire/ADS/recoil/sway, server validation
- [ ] [W] Hitscan + projectile systems with server hit validation and lag compensation
- [ ] [W] Health, damage, death, kill credit
- [ ] [W] Immune starter arsenal: Vaccine AR, Antibody Shotgun, WBC Sniper, Vitamin C Grenade
- [ ] [W] Pathogen starter arsenal: Infection AR, Bacterial Shotgun, Viral Sniper, Toxic Grenade
- [ ] [W] Hit markers, headshots, kill feed, damage indicators
- [ ] [W] Heavy weapons: Antibody MG, Spore MG, Antibiotic/Acid/Replication launchers, cannons

## Phase 4 — First battlefield and objectives
- [ ] [F] Round/stage state machine (Lobby → Stage 1 → 2 → 3 → End), timers, team scores
- [ ] [F] Stage 1 "The Skin" map built from code at huge scale (pores as tunnels, follicles, sweat glands, capillaries, multiple lanes, verticality)
- [ ] [F] Objective system: capture/breach points with progress, contested logic
- [ ] [F] Stage transition: teleport teams, rebuild/stream next map

## Phase 5 — Stages two and three
- [ ] [F] Stage 2 "The Nose": nasal hairs, mucus barriers, cilia, airflow tunnels
- [ ] [F] Stage 3 "The Brain": neurons as power lines, synapses, central neural core objective
- [ ] [F] Environmental life: pulsing tissue, flowing particles, moving cilia, electrical impulses

## Phase 6 — UI, audio, VFX, cinematics
- [ ] [F] HUD: health, ammo, abilities, objective bar, stage indicator, timer, team score (faction-themed)
- [ ] [F] Scoreboard and match-end screen
- [ ] [F] Defeat cinematic: core destroyed → human character, X eyes, ragdoll, victory/defeat text
- [ ] [F] Abilities framework (cooldowns validated on server) + first ability per faction
- [ ] [ ] Audio pass (needs real sound assets — see PROJECT_STATE asset list)

## Phase 7 — Progression, balance, polish
- [ ] DataStore profile: XP, levels, kills, wins
- [ ] Class selection (Neutrophil, Macrophage, T-cell / Influenza, Corona, Bacterium)
- [ ] Unlocks and cosmetics
- [ ] Additional modes: Elimination, Domination, Survival
- [ ] Performance pass with 16+ players
