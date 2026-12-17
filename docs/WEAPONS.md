# COLD WARS — Weapons & Combat

Owner: weapons thread. Files: `src/shared/Weapons`, `src/server/Combat`, `src/client/Weapons`.
Script inventory, remotes and attributes are listed in `docs/PROJECT_STATE.md` (Weapons section).

## 1. How the pieces fit

```
 CLIENT (StarterPlayerScripts.Client.Weapons)            SERVER (ServerScriptService.Server.Combat)
 ┌───────────────────────────────┐   WeaponFire      ┌──────────────────────────────┐
 │ WeaponController              │ ────────────────▶ │ WeaponService                │
 │  input, ammo prediction,      │   WeaponAction    │  ammo / reload / equip /     │
 │  seeded spread, raycasts,     │   WeaponThrow     │  fire-rate / spread floor     │
 │  recoil (CameraController),   │   AbilityUse      │  ├─ HitValidation (+History) │
 │  speed (MovementController)   │                   │  ├─ ProjectileService ─ Zone │
 │  └─ Viewmodel (parts + arms)  │ ◀──────────────── │  └─ DamageService ─ Status   │
 │ CombatFxController (others'   │   WeaponState     │ AbilityService               │
 │  shots, projectiles, zones)   │   CombatFeedback  │ TrainingDummyService (Studio)│
 │ CombatHudController (HUD)     │   KillFeed/ShotFx │                              │
 └───────────────────────────────┘   ProjectileFx    └──────────────────────────────┘
          shared: Shared.Weapons (CombatConfig, WeaponRegistry + Definitions, Ballistics,
                  ModelBuilder, StatusEffects, Loadouts, Abilities, SoundLibrary)
```

**A hitscan shot, end to end**
1. Client picks a random `seed`, computes its current spread (stance, movement, bloom, ADS) and
   generates pellet rays with `Ballistics.pelletDirections(aim, spread, pellets, seed)`.
2. Client raycasts each pellet, draws tracers/impacts immediately, sends
   `{id, seq, origin, aim, spread, seed, hits = {{i, part, pos}}}`.
3. Server (`WeaponService.onFire`): rate-limit → payload types → `seq` increasing → origin within
   7 studs of the head → equipped weapon matches → equip time over → ammo → fire-rate budget →
   spread not tighter than physically possible → regenerates the **same** pellet rays from the seed.
4. Each claim goes through `HitValidation`: live enemy target, point on the regenerated ray,
   in range, inside the target part at its current position **or any recorded position in the last
   `ping*2+0.1` s (max 0.35 s)** ("rewind-lite" lag compensation), and no wall in between.
5. Damage = falloff(distance) × hit-zone multiplier (× bonus vs tag) → `DamageService:ApplyDamage`.
   Status effects (infection, spores, tags) applied; kill credit, assists, kill feed, hitmarkers.
6. Server broadcasts tracer endpoints to everyone else (`ShotFx`, unreliable).

**A projectile shot**: client sends aim + seed; server spawns the authoritative projectile
(`ProjectileService`, pure math + spherecasts, no physics parts), tells every client once
(`ProjectileFx "spawn"`); every client simulates an identical cosmetic copy with the same
`Ballistics.stepProjectile`. The shooter sees their own copy instantly (prediction keyed by `seq`).
Impact/fuse → `"explode"` → radius damage with line-of-sight and falloff, zones, split bomblets.

**Never trusted from the client**: damage, hit zone multipliers, kills, ammo, reload completion,
fire rate, explosion results, projectile positions, cooldowns.

## 2. Combat rules
- 100 HP. Hit zones: Head (weapon `head` multiplier), Body ×1, Limb (weapon `limb` multiplier).
  A part attribute `Hitzone` overrides the name-based mapping for custom rigs.
- No friendly fire (`CombatConfig.FriendlyFire`). Self-damage from your own explosives is scaled
  by `selfDamageMultiplier` (30–50%).
- Spawn-protected characters (`SpawnProtected`) take no damage; **firing or throwing ends your own
  spawn protection** (`CharacterService:EndSpawnProtection`).
- Assist: ≥25 damage within 10 s before the kill. DoT kills credit the last attacker.
- Movement spread multipliers: Stand 1, Crouch 0.75, Prone 0.55, Slide 1.4, Airborne 2.
- Cannot fire while sprinting or mantling; pressing fire drops sprint; 0.18 s sprint-to-fire delay.
- Hits on objective cores (`ObjectiveCore` attribute) call `ObjectiveService:DamageCore`;
  explosions damage cores in radius. Barriers/traps in `workspace.CombatObjects` with a `Health`
  attribute take bullet and explosion damage.

## 3. Arsenal and balance

TTK = time to kill a 100 HP target with body shots at close range (first shot at t = 0).

### Immune System (clean, precise, defensive)
| Weapon | Slot | Dmg | RPM | Mag | Body shots | TTK | Head shots | Identity |
|---|---|---|---|---|---|---|---|---|
| Vaccine Assault Rifle | Primary | 25 | 600 | 30 | 4 | 0.30 s | 3 | Lowest recoil AR, all-rounder |
| Cytokine SMG | Primary | 20 | 900 | 35 | 5 | 0.27 s | 4 | Full move speed, falls off past 22 studs |
| Antibody Shotgun | Primary | 15×8 | 75 | 6 | 1 (point blank) | — | — | Pump; shell-by-shell interruptible reload |
| Leukocyte Lance (WBC Sniper) | Primary | 90 | 46 | 5 | 2 | 1.30 s | 1 | Hits **tag** the target for the whole team (5 s) |
| Interleukin Burst Rifle | Primary | 22 ×3-burst | 200 bursts | 24 | 5 (2 bursts) | 0.30 s | 3 | Medic rifle; tap bursts |
| Opsonin Carbine | Primary | 34 | 420 | 20 | 3 | 0.29 s | 2 | Engineer semi-auto carbine |
| Complement DMR | Primary | 42 | 240 | 12 | 3 | 0.50 s | 2 | Semi-auto marksman, no one-shots; **×1.25 vs Bacteria** (Dendritic class) |
| Antibody Machine Gun | Primary | 22 | 720 | 100 | 5 | 0.33 s | 4 | Suppression; 5 s reload, 0.8× move |
| Antibiotic Launcher | Primary | 20 direct + 85→20 splash (r12) | 60 | 1 | — | — | — | Leaves 4 s haze; **×1.4 vs Bacteria** |
| Immune Response Cannon | Primary | 40 direct + 85→30 splash (r8) | 50 | 4 | — | — | — | 0.9 s charge; fast orb |
| Interferon Pistol | Secondary | 30 | 400 | 12 | 4 | 0.45 s | 3 | Accurate semi-auto (Assault, Support) |
| Lysozyme Machine Pistol | Secondary | 17 | 780 | 18 | 6 | 0.38 s | 5 | Full-auto close-range backup (Rusher, Recon, Sniper) |
| Perforin Revolver | Secondary | 52 | 150 | 6 | 2 | 0.40 s | 2 | Slow heavy six-shooter (Breacher, Demolition, Heavy) |
| Vitamin C Grenade | Grenade | 100→15 (r16) | — | 2/life | — | — | — | 2.2 s fuse; haze heals allies 8/s, burns enemies 8/s |

### Pathogens (aggressive, lingering, unpredictable)
| Weapon | Slot | Dmg | RPM | Mag | Body shots | TTK | Head shots | Identity |
|---|---|---|---|---|---|---|---|---|
| Infection Assault Rifle | Primary | 21 | 720 | 32 | 5 | 0.33 s | 3 | Hits stack **Infected** (4 dps/stack, 3 max, 2.5 s) |
| Flagellum SMG | Primary | 20 | 950 | 40 | 5 | 0.25 s | 4 | Fastest killer up close, shortest range, bouncy |
| Bacterial Shotgun | Primary | 12×7 | 160 | 8 | 2 | 0.38 s | — | Semi-auto drum: wins follow-ups, rarely one-shots |
| Viral Sniper Rifle | Primary | 78 | 56 | 6 | 2 | 1.07 s | 1 | Injects **Viral Load** (6 dps, 3 s): body + DoT ≈ 96 |
| Plasmid Burst Rifle | Primary | 22 ×3-burst | 200 bursts | 24 | 5 (2 bursts) | 0.30 s | 3 | Medic rifle; tap bursts |
| Capsid Marksman Rifle | Primary | 42 | 240 | 12 | 3 | 0.50 s | 2 | Recon option; mirror of the Complement DMR |
| Spore Machine Gun | Primary | 18 | 840 | 120 | 6 | 0.36 s | 4 | Hits **slow** the target 15% (0.8 s) |
| Replication Launcher | Primary | 15 direct + 40 burst → 4 bomblets × 32 | 60 | 2 | — | — | — | Punishes grouped defenders |
| Acid Launcher | Primary | 15 direct + 30 splash | 90 | 3 | — | — | — | 6 s acid pool: 16 dps + 20% slow |
| Mutation Cannon | Primary | 35 direct + 95→30 splash (r13) ±15% | 45 | 3 | — | — | — | 1.1 s charge; slow, unstable orb |
| Toxin Burst Pistol | Secondary | 18 ×3-burst | 180 bursts | 15 | 6 (2 bursts) | 0.47 s | 4 | Burst sidearm (Assault, Support, Specialist) |
| Pilus Machine Pistol | Secondary | 17 | 780 | 18 | 6 | 0.38 s | 5 | Full-auto close-range backup (Rusher, Recon) |
| Prion Hand Cannon | Secondary | 52 | 150 | 6 | 2 | 0.40 s | 2 | Slow heavy six-shooter (Breacher, Demolition, Heavy) |
| Toxic Grenade | Grenade | 35→10 (r10) | — | 2/life | — | — | — | 8 s vision-blocking cloud, 12 dps |

### Balance reasoning
- **Mirrors, not copies.** Each immune weapon has a pathogen counterpart in the same TTK band
  (±0.05 s) with a different *shape*: immune = burst damage + precision + team utility (tagging,
  healing haze); pathogen = slightly lower burst + damage-over-time, slows and area denial.
- **DoT is cleansable** (Healing Capsule) and does not count toward one-shot thresholds, so the
  Viral Sniper never body-shot kills outright and the Infection AR's edge only shows in longer fights.
- **Heavies trade mobility**: MGs 0.8× move speed, cannons 0.75×, long reloads.
- **Launchers can't spam**: 1–3 round magazines, visible projectiles, LOS-checked splash.
- **Shotguns split the role**: Antibody = one-shot pump (punishes misses); Bacterial = consistent
  two-tap (punishes not finishing fights).
- Tuning knobs: change the numbers in `Definitions/*`; `WeaponRegistry` validates on startup and warns
  (in Output) on missing/invalid fields.

## 4. Abilities (key F)
| Faction | Ability | Effect | Cooldown | Counterplay |
|---|---|---|---|---|
| Immune | Healing Capsule | Heal 50 over 3 s, cleanse negative statuses | 20 s | Burst them before it lands |
| Immune | Antibody Shield | 9×7 wall, 350 HP, 12 s, blocks bullets/projectiles | 25 s | Shoot it, flank, wait |
| Immune | Immune Boost | −20% damage taken, 6 s | 28 s | Disengage |
| Immune | Healing Pulse (Medic) | You + allies within 16 studs heal 40 over 3 s, cleansed | 22 s | Split the medic off, burst first |
| Pathogen | Mutation | −30% damage taken, −10% speed, 6 s | 25 s | Explosives, reposition |
| Pathogen | Infectious Trap | Proximity pod (max 2): toxic burst + reveals victim | 18 s | Pods glow; shoot them (30 HP) |
| Pathogen | Replication Decoy | Running copy of you, 6 s, 40 HP | 18 s | Decoys never shoot |
| Pathogen | Symbiotic Bloom (Medic) | You + allies within 16 studs heal 40 over 3 s, cleansed | 22 s | Split the medic off, burst first |
| Pathogen | Biofilm Wall (Engineer) | 9×7 wall, 350 HP, 12 s, blocks bullets/projectiles | 25 s | Shoot it, flank, wait |

### Classes: 8 per faction, one per role
| Role | Immune class | Immune primary | Pathogen class | Pathogen primary |
|---|---|---|---|---|
| Assault / Offense | Rifleman | Vaccine AR | Influenza | Infection AR |
| Tank / Heavy | Macrophage | Antibody Shotgun **or** Antibody MG | Bacterium | Bacterial Shotgun **or** Spore MG |
| Support / Medic | Dendritic | Interleukin Burst Rifle + Healing Pulse | Spreader | Plasmid Burst Rifle + Symbiotic Bloom |
| Recon / Sniper | T-cell | Leukocyte Lance **or** Complement DMR | Corona | Viral Sniper **or** Capsid DMR |
| Engineer / Defense | Lymphocyte | Opsonin Carbine + Antibody Shield | Armored | Replication Launcher + Biofilm Wall |
| Flanker / Infiltrator | Neutrophil | Cytokine SMG | Swarm | Flagellum SMG |
| Specialist / Area denial | B-cell | Antibiotic Launcher | Toxic | Acid Launcher + Infectious Trap |
| Demolition / Siege | Heavy | Immune Response Cannon | Mutant | Mutation Cannon |

Data: `Loadouts.Classes`, `Loadouts.Roles`/`ClassRoles`, `Loadouts.PrimaryOptions`. Classes unlock by
player level (`Unlocks.luau`; all unlocked in Studio). The menu sends `RequestLoadout(className, primary?)`;
the server only accepts a primary listed for that class. Bots of option classes roll one primary per spawn.

## 4b. Ultimates (key X)
A meter above the ammo panel fills from damage dealt (0.12 per point), kills (+18), assists (+8) and 0.35 per second alive. It is kept through death and resets on team change or match end. At 100, press X (D-pad down, or ULT on touch).
- **Cytokine Storm (Immune):** tags every enemy in sight within 45 studs for 8 s, heals allies within 30 studs for 60 and gives them Boosted.
- **Outbreak (Pathogen):** viral burst, 120→30 damage within 16 studs (no self damage), then a 7 s infectious cloud that blocks vision.

## 5. Controls
| Action | Keyboard/mouse | Gamepad |
|---|---|---|
| Fire / charge (hold) | Mouse1 | R2 |
| Aim down sights (hold) | Mouse2 | L2 |
| Reload | R | X |
| Primary / secondary | 1 / 2 / mouse wheel | Y (swap) |
| Grenade | G | R1 |
| Ability | F | L1 |
| Inspect | H | — |
| Class menu | B | D-pad up |

Touch: FIRE (hold), AIM (hold), R, G, F and ⇄ buttons, registered through the foundation's `TouchControlsController` (slots in `Shared/Config/TouchConfig`).

## 6. Testing in Studio
1. `rojo serve`, connect the Rojo plugin, press **Play** (Studio's Play, not Play Here).
2. Four training dummies spawn ~40–160 studs in front of the Immune spawn (Studio only;
   `CombatConfig.TrainingDummies.Enabled`). Use **Team test (2+ players)** from the Test tab
   to test player-vs-player and replication.
   Three enemy **bots** also spawn (CombatConfig.Bots.FillInStudio, 0 = off) and walk toward your
   spawn: they pathfind, take cover-less strafing fights, burst-fire real weapons with aim error,
   reload, and respawn. Game modes can use `BotService:Spawn(team, cframe?, className?, respawn?, tier?)`.
3. Check list:
   - Hitmarker on body hit (white), headshot (gold), kill (red) + "ELIMINATED" text + kill feed entry.
   - Vaccine AR kills the static dummy in 4 body shots / 3 head shots at < 60 studs; more at range.
   - Shotgun one-shots at point blank, not at 30 studs.
   - Strafing dummy: hits register while it moves (lag compensation).
   - Reload: R mid-mag keeps the spare round count right; shotgun reload can be interrupted by firing.
   - Sniper ADS shows the scope overlay and zooms; tagged target gets a red outline for its enemies.
   - Launchers: splash damages the dummy behind a thin wall only if it has line of sight.
   - Grenades bounce and explode after their fuse; Toxic cloud blocks vision.
   - Switch to Pathogen (team request) and repeat with the pathogen arsenal.
4. Output warnings to watch: `[WeaponRegistry] ...` (bad definition),
   `[WeaponService] <name> exceeded N rejected shots` (anti-cheat false positives: raise tolerances in
   `CombatConfig.Validation`).

### Visual effects
Each weapon has a style entry in `Shared/Weapons/VfxProfiles.luau` (muzzle: Spark/Burst/Squirt/Spores/Plasma/Glob; tracer: Line/Beam/Droplets/Wobble/None; impact: Spark/Splash/Ooze/Spore/Antibody; explosion: Citrus/Toxic/Plasma/Mutation/Antibiotic/Acid/Replicate). `CombatFx.shot` draws the whole shot from it, for the shooter and for everyone else. A new weapon with no entry falls back to Spark/Line/Spark. Deaths play `CombatFx.elimination`: Pathogens burst into green capsid spikes and goo, Immune cells lyse into pale glass shards.

### Weapon finishes (Armory)
Open the class menu (B) and press ARMORY. Every faction weapon has a row with your kill count and one chip per finish. Faction finishes unlock by level (6, 14, 24, 40). Veteran and Apex unlock per weapon at 50 and 200 kills with it. Finishes only recolour the part-built model (first and third person); stats and effect colours never change. Everything is unlocked in Studio (`Unlocks.UnlockAllInStudio`).

### Death recap
When you die, a panel shows who eliminated you, with which weapon, whether it was a headshot and how much health they had left. Below that, up to four lines list everyone who damaged you that life (hits, headshots, total damage). It clears on respawn or after `CombatConfig.Feedback.DeathRecapTime`.

## 7. Performance notes
- `CombatUtil.targets()` is built once per server frame and shared by bots, explosions, zones and position history (read-only list).
- The client FX budget (`CombatFx.overBudget`, 350 live effects) is a counter, not a folder scan.
- Server: world raycast params cached for 0.2 s; one ShotFx broadcast per shot (FireAllClients);
  projectiles are pure data (no physics parts); statuses and zones tick at 4 Hz; position history 30 Hz.
- Client: impacts skipped beyond 300 studs or when > 350 effect parts are alive; other players'
  shots beyond 600 studs draw nothing; hit-flash Highlights capped at 6 (Roblox renders max 31).
- Watch in the MicroProfiler: `ColdWarsWeapons` render step, Heartbeat of ProjectileService.

## 8. Known limitations / next steps
- Placeholder art: weapons and arms are built from parts (`ModelBuilder`). Real meshes drop in as
  `ReplicatedStorage.Assets.Weapons.<WeaponId>` with the same Handle + Muzzle/Aim/LeftGrip attachments.
- All sounds are empty slots in `SoundLibrary` (no invented IDs).
- Reload/equip/inspect are procedural viewmodel curves; replace with animation tracks when assets exist.
- Hip-fire vs ADS spread is trusted within the server's spread floor (a cheater can claim ADS
  accuracy while hip-firing, never better than that).
- Third-person weapon is welded in front of the chest; a proper aiming arm pose needs the
  foundation thread's pose layer to read the `Aiming` attribute.
