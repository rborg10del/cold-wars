# COLD WARS

> **New to Roblox development? Read [docs/START_HERE.md](docs/START_HERE.md) first.** It walks you from installing Studio to pressing Play, step by step.

A Roblox multiplayer shooter set inside the human body: the **Immune System** (white blood cells) versus the **Pathogens** (viruses and bacteria), fought across a multi-stage invasion (Skin → Nose → Final Organ).

All game code lives in this repository as Luau files and is synced into Roblox Studio with **Rojo**. You do not copy-paste scripts into Studio by hand.

## One-time setup (about 10 minutes)

1. **Install Roblox Studio** if you have not already.
2. **Install Rokit** (the tool manager that installs Rojo for you):
   - Windows (PowerShell): `Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression`
   - macOS / Linux (Terminal): `curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash`
   - Close and reopen your terminal afterwards.
3. **Get the code**: `git clone https://github.com/rborg10del/cold-wars.git` then `cd cold-wars`.
   (No git? Use GitHub's green "Code" button → "Download ZIP", unzip, and open a terminal in that folder.)
4. **Install the project tools** (Rojo, Selene, StyLua, Lune at the versions in `rokit.toml`): `rokit install`
5. **Install the Rojo Studio plugin**: `rojo plugin install` (restart Studio afterwards). You should now see a **Rojo** button in Studio's Plugins tab.

## Every time you work on the game

### Option A: live sync (recommended)

1. In a terminal inside the project folder: `git pull` then `rojo serve`
2. Open Roblox Studio, create a new **Baseplate** place (or open your saved Cold Wars place).
3. Plugins tab → **Rojo** → **Connect**. Studio now mirrors the repository. Any file change in the repo shows up in Studio instantly.
4. Press **Play** (F5) to test with one player, or Test tab → **Clients and Servers** → 2–4 players to test teams and combat.

Delete the default `Baseplate` part and `SpawnLocation` if they exist; the game builds its own maps and spawns from code.

### Option B: build a place file

`rojo build -o ColdWars.rbxlx`, then double-click `ColdWars.rbxlx` to open it in Studio.

## Controls (current)

| Input | Action |
|---|---|
| WASD | Move (momentum based) |
| Shift (hold) | Sprint |
| C / Ctrl | Crouch (tap) · Slide (while sprinting) |
| Z | Prone (toggle) · Dive (while sprinting) |
| Walk into a vine | Climb (Space jumps off, C lets go) |
| Space | Jump · Mantle/vault when facing a ledge |
| Q / E | Lean left / right (hold) |
| V | Toggle first/third person (debug) |
| M | Team menu (lobby only) |
| Tab (hold) | Scoreboard |
| P | Settings (sensitivity, FOV, camera bob, effects) |
| F4 | Debug panel (Studio / place owner only) |

On phones/tablets, on-screen buttons appear on the right: **RUN** (sprint toggle), **DUCK** (crouch, or slide while running), **PRONE**, and ◀ ▶ (hold to lean). Test them in Studio with the Device Emulator.

## How a match flows

1. **Lobby** in The Artery (the movement training course inside a giant blood vessel). With 1+ players a 15 s countdown starts (`GameConfig.MinPlayersToStart` / `LobbyTime`). Press **M** to switch sides.
2. **Stage 1 — The Skin**. Pathogens attack, Immune defends. Capture **A (Hair Follicle)**, then destroy **B (Basement Membrane Node)** by standing in its zone or shooting it.
3. **Stage 2 — The Nose** and **Stage 3 — The Brain** run the same way. If the timer runs out, the Immune System wins. Other matches rotate through Domination, Elimination and Survival.

Solo testing tip: in `src/shared/Config/GameConfig.luau` lower `LobbyTime` and `CaptureTime` while testing.

## Checks without Studio

```
rojo build -o build/place.rbxl
lune run tools/smoke/foundation.luau build/place.rbxl
lune run tools/smoke/maps.luau build/place.rbxl
lune run tools/smoke/weapons.luau build/place.rbxl
```

## Where things live

**First time testing? Read `docs/PLAYTEST.md`.**

See `CLAUDE.md` for architecture rules and `docs/PROJECT_STATE.md` for the running record of every script, system, asset dependency and outstanding task. `TASKS.md` is the ordered roadmap. `docs/DECISIONS.md` lists design/technical decisions you can overturn.

## Saving progress (XP / levels)

Player profiles use DataStores. To test saving in Studio: Home → Game Settings → Security → turn on **Enable Studio Access to API Services** (the place must be published first). Without it the game still runs; progress just isn't saved.

## Troubleshooting

- **Rojo says "connection refused"**: `rojo serve` is not running, or it is running in a different folder.
- **Nothing happens on Play**: open View → Output. Every system logs `[ColdWars]` / `[Loader]` lines; a red error names the failing file.
- **"rokit: command not found"**: reopen your terminal after installing Rokit.
