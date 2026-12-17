# Sounds — how to add them (no code needed)

Every sound in COLD WARS is already wired up. Each one is a slot with an empty id, so the
game is silent until you paste a real sound id into the slot. **We never invent ids**: pick
sounds yourself from the Creator Store (free) or upload your own.

## How to add one sound (2 minutes)
1. In Roblox Studio open **View > Toolbox**, pick the **Audio** tab (or browse
   create.roblox.com > Creator Store > Audio). Search with the terms below.
2. Prefer sounds made by the **Roblox** account (filter Creator = Roblox): they are free,
   licensed and public, so they play in your game. User-uploaded sounds can be private and
   play silently.
3. Right-click the sound > **Copy Asset ID** (a number).
4. Open the file listed below, find the slot and set `id = "rbxassetid://<that number>"`.
   Save; Rojo syncs it into Studio. Tune `volume` (0..1) if it's too loud/quiet.

## Weapons, hits and kills — `src/shared/Weapons/SoundLibrary.luau`
Every weapon points at one of these slots through its `audio` table (e.g. the Vaccine AR uses
`RifleFire` + `Reload`). Fill a slot once and every gun that uses it plays it.

| Slot | Plays when | Search terms |
|---|---|---|
| `RifleFire` | Vaccine AR, Infection AR, Complement DMR shoot | "rifle shot", "assault rifle single shot" |
| `SMGFire` | Cytokine SMG, Flagellum SMG | "smg shot", "submachine gun" |
| `PistolFire` | pistols, machine pistols, revolver, hand cannon | "pistol shot", "handgun" |
| `ShotgunFire` | both shotguns | "shotgun blast" |
| `SniperFire` | Leukocyte Lance, Viral Sniper | "sniper shot", "rifle crack" |
| `LMGFire` | Antibody MG, Spore MG | "machine gun shot" |
| `LauncherFire` | launchers | "grenade launcher", "thump" |
| `CannonFire` / `Charge` | the faction cannons | "energy cannon", "charge up" |
| `Reload` / `ShellInsert` / `BoltReload` | reloads | "reload", "shotgun shell", "bolt action" |
| `DryFire`, `Equip` | empty mag click, weapon swap | "gun click empty", "weapon equip" |
| `Explosion`, `Splash` | grenades, rockets, acid | "explosion", "acid splash", "goo splat" |
| `ImpactFlesh`, `ImpactWorld` | bullet impacts | "bullet impact flesh", "bullet impact" |
| `MeleeSwing`, `MeleeHit` | quick melee | "whoosh", "punch hit" |
| `Hitmarker` | you hit someone | "hitmarker", "tick" |
| **`HeadshotMarker`** | **you land a headshot (the headshot ping)** | "headshot ding", "ping", "bell ding" |
| **`KillConfirm`** | **you get a kill (kill sound)** | "kill confirm", "elimination", "chime" |
| `Medal`, `DamageTaken` | medal earned, you get hurt | "achievement", "hurt" |
| `AbilityImmune`, `AbilityPathogen` | class ability used | "power up", "magic cast" |

Want one gun to sound different from the rest? Add a new slot (e.g. `PerforinRevolverFire = { id = "rbxassetid://...", volume = 0.6 },`)
and set that weapon's `audio.fire` to `"PerforinRevolverFire"` in `src/shared/Weapons/Definitions/...`.

## Ambience — `src/shared/Config/SoundConfig.luau`
Looping background beds, crossfaded per map (`SoundConfig.Ambience` says which map gets which).
Players can turn them down with **Settings (P) > Ambience volume**. Pick sounds that loop cleanly.

| Slot | Maps | Search terms |
|---|---|---|
| `AmbienceBodyHum` | most maps (low rumble) | "low rumble", "drone ambience", "underwater ambience" |
| `AmbienceBloodFlow` | lobby artery, Brain | "heartbeat whoosh", "blood flow", "underwater flow" |
| `AmbienceOutdoorWind` | Nose (face), Skin | "wind ambience", "light wind loop" |
| `AmbienceCavern` | Nostril | "cave ambience", "cave drips" |
| `AmbienceBreathing` | Nose, Nostril, Lungs (volume follows the breath) | "breathing loop", "slow breathing" |
| `AmbienceNeural` | Brain | "electric hum", "sci-fi ambience", "electricity crackle" |

Other foundation slots in the same file: footsteps (`FootstepTissue/Mucus/Hard`), `Land`,
`SlideLoop`, `Mantle`, match stingers (`StageStart`, `ObjectiveCaptured`, `Victory`, `Defeat`…),
`XpGain`, `LevelUp`, `UIClick`, `HeartbeatThump`, `Flatline`.

## Start here (smallest set that makes the game feel alive)
`RifleFire`, `SMGFire`, `PistolFire`, `ShotgunFire`, `SniperFire`, `Reload`, `Hitmarker`,
`HeadshotMarker`, `KillConfirm`, `Explosion`, `AmbienceBodyHum`, `FootstepTissue`.
