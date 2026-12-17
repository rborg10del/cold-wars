# Future improvements — shared log

Running list of things worth doing next, written by every thread so nothing is lost if a
session ends. **Append; don't rewrite others' items.** Format: `- [area] item — why (thread, date)`.
When something gets done, strike it through (`~~…~~`) and note the commit.

## Teams, bots, matches
- [bots] Bot names from a name pool (e.g. "Macrophage-07", "H1N1 Kai") instead of `BOT <class> <n>` — reads better on a 30-player scoreboard (15v15 thread, 2026-12-17)
- [bots] Difficulty scaling: fill bots start as Recruit and step up when the human side is winning big, or a lobby vote for bot difficulty (15v15 thread, 2026-12-17)
- [bots] Bots play the objective smarter in Invasion: split between attack/defend lanes and flank instead of all walking to one goal (15v15 thread, 2026-12-17)
- [bots] Server performance check with 28 bots on a live server (pathfinding cost); lower `TeamConfig.MaxFillBots` or the bot `TickRate` if the server frame time goes above ~16 ms (15v15 thread, 2026-12-17)
- [bots] Bots shown on the scoreboard with a BOT tag and in a separate colour; players can kick bots from their side to "make room" (15v15 thread, 2026-12-17)
- [teams] Party/friends join the same side; side preference remembered between matches (15v15 thread, 2026-12-17)
- [teams] Studio: set Game Settings > Places > Max Players to 30 for real 15v15 (15v15 thread, 2026-12-17)

## Sound
- [sound] Pick real sound ids for every slot (docs/SOUNDS.md lists slots + search terms) (15v15 thread, 2026-12-17)
- [sound] Per-weapon fire sounds (today guns share category slots like RifleFire); distant-shot variants (a muffled "far" layer beyond ~150 studs) (15v15 thread, 2026-12-17)
- [sound] SoundGroups for weapons/UI/music with their own volume sliders (only Ambience has one now) (15v15 thread, 2026-12-17)
- [sound] Reverb per map (SoundService.AmbientReverb: cave for Nostril, small room for Lungs) and a muffle EQ while under water/mucus (15v15 thread, 2026-12-17)
- [sound] Music: lobby track, stage-start sting, last-minute tension loop (15v15 thread, 2026-12-17)
- [sound] Real gun sounds for the new sidearms (LysozymeMachinePistol, PerforinRevolver, PilusMachinePistol, PrionHandCannon reuse PistolFire) (class thread, 2026-12-17)

## Classes and weapons
- [classes] Distinct part-built models for revolver vs machine pistol (all use the Pistol archetype today) (class thread, 2026-12-17)
- [classes] Class preview on the class cards (3D body turntable) (class thread, 2026-12-17)
- [classes] Optional auto-open of the class menu on first spawn once the lobby flow settles (class thread, 2026-12-17)
- [classes] Burst-rifle and carbine models: the new medic/engineer primaries reuse the Syringe/Organic archetypes; give them their own silhouettes (class thread, 2026-12-17)
- [classes] Medic heal feedback: a visible pulse ring and a "+HP" number for healed allies, and XP for team heals (class thread, 2026-12-17)
- [classes] Biofilm Wall look: currently a green ForceField slab; a slimy textured mesh would read better (class thread, 2026-12-17)
- [classes] Primary options for more classes (e.g. Flanker SMG vs shotgun) once there are more weapons; balance pass after a playtest (class thread, 2026-12-17)
