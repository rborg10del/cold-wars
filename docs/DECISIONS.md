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
