# MAPS — stage layouts

Overhead diagrams are rendered from the code-built maps (top-down, 1 px ≈ 0.67 stud after downscale).
**Up is −Z (the defenders' core), down is +Z (the attackers' landing zone).** Brighter fill = taller.
Yellow rings = Invasion objectives (A capture, B core). Cyan rings = Domination points.
Blue dots = Immune spawns, green dots = Pathogen spawns.

Movement reference for cover heights (MovementConfig): vault ≤ 4.2 studs, mantle ≤ 7.5 studs,
character ≈ 5 studs tall. So 3.5–4 stud walls are *vaultable* cover, 6–10 stud walls are
*mantle/stop* cover, anything over 7.5 needs a ramp.

Regenerate the PNGs after changing a stage: build the place, run the Lune exporter against it and
render with PIL (the harness lives outside the repo; see "Map diagrams" in PROJECT_STATE).

---

## Arena map — The Skin (400 × 940)

![Skin](maps/SkinStage.png)

| Element | Where | Purpose |
|---|---|---|
| **Left lane: fallen hair bridge** | x −120, z +300 → −40, deck y 24 | Attacker high ground with crate drop points; covers gate L and the left of A |
| **Middle lane: open plates** | x −60 … 60 | Main push; staggered flake walls (z 330/270/215 and −110/−150/−215) give a cover hop every ~40–60 studs |
| **Right lane: pore tunnel** | x 120–160, underground z +270 → +10 | Covered flank that pops out *behind* the stratum ridge, beside A |
| **Stratum ridge (choke)** | z 140, 10 tall | Splits the approach to A into three gates: L under the bridge (−150…−90), narrow centre (−18…18), R over the tunnel (110…160). Two 3.5-stud vault notches at x ±60 |
| **Defender high ground at A** | keratin ledges at (−75, 20) and (95, 20), 10 tall | Ramps from the Immune side, parapet facing the ridge gates |
| **Landmarks** | giant hair over A, sweat gland duct (−75, −180), purple membrane node (B) | Readable from anywhere |
| **B defence** | membrane walls z −330 (4 segments with gaps), overlooks at (±60, −420) | Final choke + defender perch |

Flow: Pathogens choose bridge / centre / tunnel → converge on the ridge gates → A. After A falls,
spawns move up (Pathogen z 260, Immune z −445) and the fight crosses the capillary and sweat gland
mid-ground to the membrane wall gaps.

## Stage 1 — The Nose, outside (Terrain, overhaul)

![Nose](maps/NoseStage.png)
(Top walkable surface below y 128; the nose and cheeks rise far above. Up = −Z.)

| Element | Where | Purpose |
|---|---|---|
| **Lip roll** | z ≈ 432, crest y ≈ 31 | Attackers' landing: high start, drop down into three lanes |
| **Moustache stubble** | z 250 → 360 | Thick colliding hairs: cover for the first push |
| **Philtrum (middle)** | groove x −16…16 between two philtral ridges (x ±42, ~15 tall) | Middle lane in a shallow valley; ridges are cover and split it from the outer lanes |
| **Cheeks (left / right)** | x ±60…200 | Outer lanes: pores (pits), crease trenches at z ≈ 170 and ≈ −135, skin flake cover (3.8 vault / 7 stop), sweat-bead films (slow) |
| **The mole** | (−118, 40), ~14 tall | Left-lane high ground over A |
| **A — Nasal Sill** | fold across x −70…70 at z −90 | Capture |
| **Alar ledges** | x ±118…182, z −306…−236, y 64, ramps down to z −150, hair-strand vines | Defender high ground over A and the nostril mouths |
| **Nostrils** | caves at x ±72 from z −350 rising into the nose; cross tunnel through the columella at z −540 | B is inside the right nostril; the left nostril is the flank route into it |
| **B — Vestibule** | (72, ~46, −470), ring of vestibule hairs | Core |

The nose leans out over the approach; beyond the play space (client backdrop) are the cheeks, the
brow and two blinking eyes looking down, and the lower lip behind the attackers.

## Stage 2 — The Nostril (Terrain, overhaul)

![Nostril](maps/NostrilStage.png)
(Top walkable surface below y 128; brighter = higher; white lines = 10-stud contours. Up = −Z.)

| Element | Where | Purpose |
|---|---|---|
| **Nasal hair forest** | z 350 → 470 | Attacker entry; trunks (6–10 wide) are cover and break sightlines |
| **Septum ledge (left, high)** | x −175…−118, y 18, z 340 → 40, ramps both ends, two cilia vines | Attackers' elevated lane |
| **Cilia bed (choke 1)** | z 180 → 260, eight vault-height clumps | Middle-lane cover chain |
| **Inferior turbinate ridge (right)** | x 95, crest y 30, z 296 → 64, ramps both ends; tunnel through it at z 180 | Right high lane; tunnel links the floor with the hidden channel behind the ridge |
| **A — Mucus Gland** | bowl at (0, ~4, 40), slowing mucus film | Capture; overlooked from the septum arch |
| **Septum arch** | wall to wall at z −54…−28, top y 44, two tissue columns; wall ramps up from the defenders' side | Defender overhang over A; links to the high walk |
| **Middle turbinate** | hangs off the left wall z −88 → −272; crest walk y 72 → 80; meatus channel underneath | High route (arch → walk → plateau) and a low wet flank under it |
| **Mucus curtain (choke 2)** | z −150, x −52…160, gaps at x −2 / 64 / 124 | Forces the floor push through known gaps |
| **Olfactory plateau** | z < −330, bone, top y 58, 18-stud cliff with two vines; ramp on the right wall; tunnel from the cliff foot (x 44) rising onto the plateau behind the core | B defence |
| **B — Olfactory Gateway** | (0, 58, −420), nerve fibres, bone ribs as cover | Core |

Beyond the play space (client backdrop): the face and giant hairs out through the nostril (+Z),
hanging mucosa lobes and vessels on the roof, the throat chamber with giant beating cilia (−Z).

## Stage 3 — The Lungs (Terrain, overhaul)

![Lungs](maps/LungStage.png)
(Top walkable surface below y 128; brighter = higher; white lines = 10-stud contours. Up = −Z.)

| Element | Where | Purpose |
|---|---|---|
| **Trachea** | z 680 → 190, tube radius 56, cartilage rings, floor y 6 | Attacker entry: long contested lane; ring ridges are low cover |
| **A — Carina Junction** | sphere room at (0, ~4, 175), carina shelf (x ±34, z 84…112, top y 34) above it | Capture; the shelf overlooks it from the defenders' side |
| **Bronchi (left / right)** | from the junction to the chamber, floor steps 4 → −16; two cross bronchioles at z 40 and z −70 | Two flank lanes with rotations between them; mucus plugs as cover |
| **Alveolar chamber** | ellipsoid at (0, 70, −330), 600 × 460, floor ≈ −20 | Final arena; clover-shaped alveolar clusters are walkable mounds and cover; capillary bridges overhead |
| **B — Alveolar Exchange** | (0, ~−20, −360), ring of sacs, exchange vessels | Core |

Beyond the play space (client backdrop): cilia beating along the trachea roof, air sacs on the
chamber roof that swell with every breath, capillaries carrying red cells between them, oxygen
motes drifting deeper on each inhale, and the larynx (vocal folds, pulsing throat) behind the mouth.

## Arena map — The Brain (360 × 900)

![Brain](maps/BrainStage.png)

| Element | Where | Purpose |
|---|---|---|
| **Lanes** | left (x −120), middle (x 0), right (x 120) separated by gyri at x ±60 (19 tall) | Gyri breaks at z ±240 and 0 are the crossing points |
| **Upper level: glial decks** | towers at x ±120, deck y 45; axon bridges across at z 40 and z 300 | Vertical fights and rotations over the lanes |
| **Middle lane cover chain** | nodules at z 240/200/120/−110/−160/−300, alternating x ±18 | Cover without forming a corridor |
| **Chokes** | gyrus breaks; the A cleft is crossed by the z 40 bridge | |
| **Defender high ground at B** | walkable gyrus ridgeline (x ±60, z −390 → −260, y 19) with ramps from behind the core and parapets facing north | Covers the last approach and both side lanes |
| **Landmarks** | four neuron somas with dendrite trees, presynaptic bulb above A, arcing neural core (B) | |

## Lobby — The Artery (VesselHub)

The Proving Grounds training course (mantle walls, vault rails, slide ramp, crawl tunnels,
lean cover, climb tower, dive lane, signs) laid on the plasma floor of a giant artery:
an arc of endothelium panels (apex y ≈ 107) with glowing elastin bands on the heartbeat,
glassy valve membranes at both ends, branch openings labelled SKIN ▸ / NOSE ▸ / BRAIN ▸,
red blood cells and platelets streaming overhead and a pulsing heart beacon over the centre.
`GameConfig.LobbyMap = "VesselHub"`; set it back to `"ProvingGrounds"` for the plain grey course.
