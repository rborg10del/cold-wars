# ANIMATION — making clips for COLD WARS

The game animates every body procedurally today (directional stepping, momentum lean, idle
weight shift; `CharacterPose.gait`). Real clips replace it **state by state**: paste an id into
`src/shared/Config/AnimationConfig.luau` → `Slots`, and the next playtest uses it for that state.
Nothing else needs changing.

## Rig and rules
- Rig: **R15**, default proportions (Studio: Avatar tab → Rig Builder → R15 → Block Rig).
- Make every locomotion clip **in place** (no root motion: the HumanoidRootPart must not move).
- Loop the looping clips (Idle, Walk*, Run*, Sprint, Crouch*, Prone*, Slide, Fall, Climb).
- Leave arm keys **out** of locomotion clips when the body holds a weapon? No: key the arms
  for an empty-handed run. The weapon hold pose is layered on top in code.
- Publish (File → Publish to Roblox in the Animation Editor), copy the id, paste as
  `"rbxassetid://<id>"`. Animations must be owned by you (or the group) that owns the place.

## Slots, in priority order (biggest visual payoff first)
| Slot | What | Loop | Notes |
|---|---|---|---|
| `Idle` | Standing, weapon-ready breathing | yes | 2–4 s, subtle |
| `WalkF` / `WalkB` / `WalkL` / `WalkR` | 8-way walk set (diagonals are blended) | yes | stride ≈ 12 studs/s at 1x |
| `RunF` / `RunB` / `RunL` / `RunR` | Jog set | yes | 17 studs/s at 1x; optional (Walk stretches) |
| `Sprint` | Forward sprint, leaning, weapon low | yes | 26 studs/s at 1x |
| `CrouchIdle`, `CrouchF/B/L/R` | Crouched set | yes | 9 studs/s at 1x |
| `Slide` | Feet-first slide pose | yes | short loop, mostly static |
| `Jump` | Take-off | no | one-shot, ~0.25 s |
| `Fall` | Airborne loop | yes | |
| `LandHard` | Heavy landing absorb | no | one-shot, ~0.35 s |
| `ProneIdle`, `ProneCrawl` | On the belly | yes | crawl 3.5 studs/s at 1x |
| `Mantle`, `Vault` | Climb onto / hop over a ledge | no | 0.42 s / 0.38 s (MovementConfig) |
| `Dive` | Forward dive to belly | no | ~0.3 s flight |
| `Climb` | Hand-over-hand on a vine | yes | |

A state switches to clips when its key slot is filled (`AnimationConfig.States`): e.g. filling
`WalkF` alone switches walking to clips (WalkF also stands in for missing directions; backwards
plays it reversed). Fill the other directions after to remove that fallback.

## Fastest route to all of them
1. **Mixamo** (free, Adobe account): search "rifle" locomotion packs, download as FBX
   *without skin*, "in place" ticked.
2. Retarget onto R15 in **Blender** (free) with a retarget add-on (e.g. Rokoko's free plugin), or
   import straight into Studio with the Animation Editor's *Import → From FBX Animation* using an
   R15-compatible skeleton.
3. Clean up and publish in the **Animation Editor** (free) or **Moon Animator 2** (≈ $29.99, nicer).

## How blending works (for tuning)
- `AnimationController` (local player): weights per clip from speed (Walk ↔ Run) and the
  body-relative direction (cosine weights for F/B/L/R), smoothed at
  `AnimationConfig.WeightBlend`; state changes fade per `AnimationConfig.Transitions`.
- Clips play on the local Animator and replicate to everyone. Bots stay procedural.
- Procedural layers always on top: look pitch, lean, stance lowering, weapon hold/aim arms.
