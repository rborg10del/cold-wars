# First playtest guide

Everything in COLD WARS was written without access to Roblox Studio, so the first session in Studio is where we find out what feels wrong. This page tells you what to try and which number to change for each problem.

## 1. Get it running (5 min)

1. Follow the README setup (Rokit → `rokit install` → `rojo plugin install`).
2. In Studio: Home → Game Settings → Avatar → set **Avatar Type to R15** (required). The Rojo project also sets `StarterPlayer.GameSettingsAvatar = R15`, so a place made with `rojo build` already has it; check it anyway when syncing into a Baseplate.
3. `rojo serve` in the project folder, open a **Baseplate** in Studio, Plugins → Rojo → **Connect**.
4. Press **Play**. Open View → **Output**. You should see `[ColdWars] server started`, `[ColdWars] client started` and `loaded map The Artery`. Any red error names the file and line; paste it to Claude.

**F4** opens a debug panel in Studio: skip the current phase, choose the next mode, spawn enemy/ally bots, +1000 XP, respawn, progress challenges.

`GameConfig.StudioQuickTest` is on, so in Studio the lobby is 5 s, captures take 8 s and cores have 800 HP. Turn it off to test real pacing.

## 2. Movement (The Artery lobby course)

| Try | Expected | If it feels wrong, tune (in `src/shared/Config/MovementConfig.luau`) |
|---|---|---|
| WASD start/stop | Quick but not instant ramp up, short slide-out | `GroundAccel`, `GroundDecel` |
| Hold Shift | Faster run after a beat, FOV widens slightly | `SprintSpeed`, `SprintAccel`, `CameraConfig.SprintFovAdd` |
| Sprint then C | Slide with a speed burst, camera rolls | `SlideBoost`, `SlideFriction`, `SlideMaxDuration` |
| Slide down the big ramp | Slide keeps going / speeds up | `SlideSlopeGain` |
| C / Z | Crouch / prone; body and camera lower smoothly | `HipOffset`, `CameraConfig.StanceEyeOffset` |
| Crawl tunnels | Crouch fits the 5.2-stud tunnel, prone fits the 3.2 one; you can't stand up inside | `HipOffset` + tunnel sizes in `ProvingGrounds.luau` |
| Space at the numbered walls | Mantle up walls 2–7, jump only at 8 | `MantleMinHeight`, `MantleMaxHeight`, `MantleTime` |
| Sprint at the thin rails + Space | Vault over without stopping | `VaultMaxHeight`, `VaultMaxThickness`, `VaultExitSpeed` |
| Q / E behind cover | Camera peeks sideways and tilts | `LeanOffset`, `LeanAngle` |
| Jump off the ramp deck | Camera dips on landing; big falls slow you briefly | `CameraConfig.LandKick*`, `LandingHardFall` |
| Mouse look | Same sensitivity as normal Roblox | `MOUSE_BASE` in `CameraController.luau` |
| Sprint then Z | Dive forward ~10 studs, land prone, short recovery | `DiveSpeed`, `DiveUpSpeed`, `DiveRecoverTime`, `DiveCooldown` |
| Walk into the vine on the climb tower | Climb up/down/sideways, mantle over the top, Space jumps off, C lets go | `ClimbSpeed`, `ClimbDownSpeed`, `ClimbStandOff`, `ClimbJumpBack/Up` |
| Win a stage (F4 → skip) | Tissue-tunnel breach, white flash, then a flyover into the next stage (skip with any key) | `CinematicConfig` |
| V | Over-the-shoulder view to inspect your own body/poses | `CameraConfig.ThirdPerson*` |

**Known risks to check first**
- **Ramps upside-down?** All ramps come from `MapKit.ramp`. If they look reversed, fix the one line in that function.
- **Crouch/prone/slide poses look broken** (legs through the floor, body twisted): angles are in `STANCE_POSES` in `src/shared/Movement/CharacterPose.luau`.
- **Stuck after mantling**: report what wall height; `updateMantle` in `MovementController.luau`.

## 2b. Animation, atmosphere, settings

| Try | Expected | If wrong, tune |
|---|---|---|
| Walk/run/sprint in third person (V) | Legs stride with ground speed, arms swing (or bob when holding a weapon), torso leans forward at sprint. **No default Roblox walk ever plays.** | `AnimationConfig.Procedural` (`HipSwing`, `KneeBend`, `StrideLength`, `SprintLean`) |
| Legs swing backwards / knees bend forward | Joint sign is flipped | Negate the hip or knee angle in `CharacterPose.gait` |
| Jump and fall off the ramp deck | Legs tuck while rising, reach down when falling, squat on landing | `AirTuck*`, `LandSquatDepth`, `LandFullSpeed` |
| Crouch-walk, prone crawl | Shorter stride; crawl alternates arms and legs | `CrouchStrideScale`, `CrawlSwing` |
| Bots (Studio adds some) | Same gait as players | — |
| Look past the map edges on Skin / Brain | Enormous hairs / cortex folds fading into the haze | `AmbienceConfig.Vista`, `MapKit.vista` |
| Look around a stage | Floating particles near you, light pulses gently with a heartbeat, glowing veins on the ground throb with it | `AmbienceConfig.Maps.<Map>` |
| P key | Settings panel: sensitivity, ADS sensitivity, FOV, camera bob, particles, heartbeat pulse. Values persist after rejoining (needs Studio API access on) | `SettingsConfig` |
| Studio → Test → Device emulator (phone) | RUN, DUCK, PRONE and ◀ ▶ buttons on the right, plus the weapon buttons | `TouchConfig.Slots` |
| Title screen | Off in Studio. Set `GameConfig.TitleScreen.InStudio = true` to see it | `GameConfig.TitleScreen` |

## 3. Teams and bodies

Test tab → Clients and Servers → **2 players**. One should be a white blood cell (translucent white blob, purple nucleus, blue visor), the other a green spiked virus. Press **M** in the lobby to switch sides. Other players should visibly crouch, lean and look up/down.

## 3b. Combat (weapons thread)

Four training dummies stand in front of the Immune spawn and three enemy bots walk toward you (Studio only). Press **B** to pick a class; everything is unlocked in Studio.

| Try | Expected | If it feels wrong, tune |
|---|---|---|
| Vaccine AR at a dummy | 4 body / 3 head shots to kill under 60 studs; white/gold/red hitmarkers | weapon file in `src/shared/Weapons/Definitions/Immune/` (`damage`, `fire.rpm`) |
| Hold fire | Recoil climbs then partly recovers; aim really moves | `recoil` block in the weapon file |
| Right mouse | ADS zoom, tighter crosshair, slower walk | `ads.fov`, `handling.adsMoveSpeed`, `spread.ads` |
| Sprint, then fire | Short delay before the first shot | `CombatConfig.MovementSpread.SprintToFireDelay` |
| Slide / jump / land | Weapon cants while sliding, floats in air, dips on landing | `Viewmodel.luau` (`SLIDE_OFFSET`, `Land`) |
| Fight the bots | They strafe, burst fire, reload, throw grenades, launcher bots aim at your feet | `CombatConfig.Bots` (aim error, reaction, grenade chance, `Tiers`) |
| Get killed | Death recap: killer, weapon, their HP left, damage list; after ~1.4 s the camera follows your killer | `CombatConfig.Feedback.DeathRecapTime`, `.DeathCam` |
| Fill the bar above the ammo panel, press X | Immune: blue pulse tags enemies, heals allies. Pathogen: green burst + cloud | `Shared/Weapons/Ultimates.luau` |
| G / F / H | Grenade throw / class ability / inspect | ability numbers in `Shared/Weapons/Abilities.luau` |
| B → ARMORY | Weapon finishes; picking one recolours your gun at once | `Shared/Weapons/WeaponSkins.luau` |
| T next to a bot (or F4 → "Spawn 1 enemy close") | Weapon shoves forward, arc flash; 2 hits kill, 1 from behind (BACKSTAB medal) | `Shared/Weapons/Melee.luau` |
| Shoot a bot with the Lance / a shotgun | Its torso snaps back; a single 45+ hit slows it briefly | `CombatConfig.HitReactions` |
| Stand near your own grenade | A pulsing "!" marker on it (edge of screen when behind you) | `client/Weapons/GrenadeWarning.luau` |
| Kill two bots fast, then five without dying | DOUBLE ELIMINATION, then 5 STREAK callouts with XP | `Shared/Weapons/Medals.luau` |
| B → CAREER | Lifetime stats, top weapons, 18 achievements with progress bars | `Shared/Weapons/Achievements.luau` |
| P (settings) | Crosshair color/size/opacity/dot, damage numbers, high-contrast enemy outline | `SettingsConfig` |
| F4 → COMBAT | Refill ammo, full ultimate, reset ability, bot tier | `DebugService` |
| Walk into a glowing capsule station | Ammo and grenades refill | `CombatConfig.Resupply` |
| Walk over the glowing ball a dead bot leaves | "+ AMMO", part of your reserve back | `CombatConfig.Resupply.Drops` |

In Studio an orange line under the top bar shows any shot the server rejected and why (`CombatConfig.Feedback.ShowRejectsInStudio`). Lots of them, or Output's `[WeaponService] ... rejected shots`, mean the anti-cheat is too strict for your connection; raise `CombatConfig.Validation` tolerances. Full weapon tables: `docs/WEAPONS.md`.

## 4. The match

After the lobby countdown the first mode in `GameConfig.ModeRotation` starts (Invasion).
- **The Skin**: Pathogens capture **A** (hair follicle pit), then destroy **B** (purple node). Check the pore tunnel (right side), the fallen-hair bridge (left), the sweat-gland pool.
- **The Nose**: mucus barriers, sticky yellow puddles (you slow down), the airflow tunnel behind the right wall, the shelves along both walls.
- **The Brain**: walk the axon bridges between the white towers; impulses race along them.
- Win all three as Pathogens → the **host-defeat cinematic** (X eyes, ragdoll), then VICTORY/DEFEAT and the scoreboard (Tab any time).

Things to judge: are maps too big/small for your player count, do spawns feel safe, is the timer (`StageTimeLimit`) right.

## 5. Other modes

Modes rotate each match: Invasion → Domination → Invasion → Elimination → Survival → Infection (`GameConfig.ModeRotation`; reorder it to test a specific mode first). In Studio the weapons system adds a few enemy bots so objectives and Survival can be tested solo.

## 6. What to send back

For each problem: what you did, what happened, and any red Output text. Claude can fix it from that.
