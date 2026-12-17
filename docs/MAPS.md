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

## Stage 1 — The Skin (400 × 940)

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

## Stage 2 — The Nose (280 wide, 160 tall cavern)

![Nose](maps/NoseStage.png)
(Roof cut out above y 120.)

| Element | Where | Purpose |
|---|---|---|
| **Left lane: low turbinate shelf** | x −120, y 28, z 250 → −160 | Elevated lane with lip cover; ramps at both ends |
| **Middle lane: cavern floor** | x −100 … 100 | Mucosa folds, cilia fields (slow), low ridges at z 110 |
| **Right lane: high turbinate shelf** | x 122, y 50, z 150 → −300 | Sniper lane above everything |
| **Flank: airflow tunnel** | behind the right wall | Hidden route with two openings |
| **Chokes** | mucus barriers at z ≈190 and ≈−130, 3 gaps each | Force the push through known gaps |
| **Septum bridge (defender high ground)** | z −60, from the left shelf (y 28) up to the right shelf (y 50) | Connects both shelves behind A; overlooks the gland and both lanes. Two cartilage pillars below |
| **Landmarks** | nasal-hair forest at the nostril, glowing mucus gland (A), olfactory gateway with nerve fibres (B) | |

## Stage 3 — The Brain (360 × 900)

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
