# START HERE — running COLD WARS for the first time

This page assumes you have never made a Roblox game before. Follow the steps in order.
It takes about 15 minutes the first time and about 1 minute after that.

**How it works, in one paragraph:** the game is not built inside Roblox Studio by hand.
All the code lives in this folder as text files (`.luau`). A small tool called **Rojo**
copies those files into Studio for you, and keeps copying them every time they change.
So you never paste scripts into Studio; you open Studio, connect Rojo, and press Play.

---

## Part 1: one-time setup

1. **Install Roblox Studio.** Go to <https://create.roblox.com>, sign in with your Roblox
   account, and click "Start Creating" to download Studio. Open it once so it finishes installing.

2. **Open a terminal.** This is a window where you type commands.
   - Windows: press the Start key, type `PowerShell`, press Enter.
   - Mac: press Cmd + Space, type `Terminal`, press Enter.

3. **Install Rokit** (it installs Rojo and the other tools at the right versions).

   **Windows** (either way works):
   - *Easiest:* paste this into PowerShell and press Enter:
     `Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression`
   - *Or by hand:* open <https://github.com/rojo-rbx/rokit/releases/latest>, download the file
     ending in **`windows-x86_64.zip`** (for example `rokit-1.x.x-windows-x86_64.zip`), unzip it,
     and **double-click `rokit.exe`**. A window opens, says it installed Rokit, and closes.

   **Mac:** paste this into Terminal and press Enter:
   `curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash`

   Then **restart your computer** (or at least close every terminal window and open a new one).
   Check it worked: type `rokit --version` and press Enter. It should print a version number.
   If it says "not recognized", restart the computer and try again.

4. **Download the game code into a simple folder.** On Windows we use `C:\cold-wars`.
   - If you have git (PowerShell): `git clone https://github.com/rborg10del/cold-wars.git C:\cold-wars`
   - If not: on <https://github.com/rborg10del/cold-wars> click the green **Code** button →
     **Download ZIP**. Right-click the ZIP → **Extract All…** and extract it to `C:\`.
     Windows usually makes a folder *inside* a folder (`C:\cold-wars-main\cold-wars-main`).
     Open them until you see `README.md`, `default.project.json` and **`rokit.toml`** together,
     then move *that* inner folder to `C:\` and rename it to `cold-wars`.

5. **Go into the folder in the terminal.** Type exactly:
   ```
   cd C:\cold-wars
   ```
   (Mac: `cd ~/cold-wars`, or wherever you put it.)
   Check you are in the right place: type `dir rokit.toml` (Mac: `ls rokit.toml`).
   It must show the file. If it says "cannot find", you are in the wrong folder; see step 4.

6. **Install the project tools:** `rokit install`
   Rokit asks once per tool: **"Trust rojo-rbx/rojo?"** (and the same for selene, stylua and lune).
   Press **y** and Enter for each one. If you press n, that tool is skipped.
   It should finish with *"Installed and created links for 4 tools"*.
   - Says **0 tools**? Either you are not in the folder with `rokit.toml` (go back to step 5) or
     you answered n to the trust questions (run `rokit install` again and press y).
   - Check: `rojo --version` should print `Rojo 7.4.4`.
   - Already ran `rokit add rojo-rbx/rojo` earlier? That's fine; `rokit install` in this folder
     still sets everything to the versions this project uses.

7. **Install the Rojo plugin into Studio:** `rojo plugin install`
   Then close and reopen Studio. You should now see a **Rojo** button on Studio's **Plugins** tab.

## Part 2: every time you want to play

8. Open a terminal, go into the game folder, get the newest code and start Rojo:
   ```
   cd C:\cold-wars
   git pull
   rojo serve
   ```
   (Downloaded the ZIP instead of using git? Download a fresh ZIP to get updates.)
   Leave this terminal open; it should say it is listening on port 34872.

9. In Studio, create a new **Baseplate** place (File → New, or the Baseplate tile).
   In the Explorer panel on the right, delete the **Baseplate** part and **SpawnLocation**
   under Workspace if they are there. The game builds its own world.

10. **Connect:** Plugins tab → **Rojo** → **Connect**. A small Rojo window shows "Connected".
   Studio now has all the game's scripts.

11. **Turn on the Output window:** View tab → **Output**. This is where errors appear.

12. **Press Play** (the big ▶ button, or F5). In Output you should see:
    `[ColdWars] server started`, `[ColdWars] client started` and `loaded map The Artery`.

13. **Save the place** (File → Save to File, e.g. `ColdWars.rbxl`) so next time you can just
    open it and do steps 8, 10 and 12.

## Part 3: what to try first

You start in **The Artery**, a training course inside a giant blood vessel. Try:

- **WASD** to move, **Shift** to sprint, **Space** to jump.
- **Space facing a wall** (the numbered blocks) to climb up onto it; sprint at the thin rails and press Space to vault.
- **Sprint, then C** to slide. **Z** to go prone. **Sprint, then Z** to dive.
- **Walk into the green vine** on the tall tower to climb it; Space jumps off.
- **Q / E** to lean around cover. **V** switches to third person (debug).
- **M** picks your team, **P** opens settings, hold **Tab** for the scoreboard.
- **F4** opens the debug panel (Studio only): skip the countdown, add bots, pick the next mode.

After a short countdown the match starts on **Stage 1, The Skin**. Pathogens attack and
the Immune System defends. Press **F4 → spawn bots** if you are testing alone.

To test with several players: Test tab → **Clients and Servers** → pick 2 players → Start.

`docs/PLAYTEST.md` is the full checklist of what to try and which number to change if
something feels wrong.

## Part 4: when something breaks

1. Look at the **Output** window. Red lines are errors.
2. Right-click the red line → **Copy**, or select the lines and press Ctrl + C (Cmd + C on Mac).
   Include a few lines above and below it.
3. Paste it into the project chat with one sentence about what you were doing
   ("I pressed Play and nothing happened", "I fell through the floor on the Nose stage").
4. A screenshot helps for anything visual (Windows: Win + Shift + S, Mac: Cmd + Shift + 4).

Common problems:

| What you see | Fix |
|---|---|
| `rokit` is "not recognized" | Restart the computer after step 3. Still missing? Re-run the Rokit installer. |
| `rokit install` says "Installed 0 tools" | You are not in the folder that contains `rokit.toml` (step 5), or you answered n to "Trust …?" (run it again, press y). |
| `rojo` is "not recognized" / "command not found" | Run `rokit install` inside the game folder (step 6) and answer y to the trust questions. |
| No Rojo button in Studio | Run `rojo plugin install` again and restart Studio. |
| Rojo says it can't connect | Make sure `rojo serve` is still running in the terminal (step 8). |
| Characters look like blocky default avatars, or arms/legs bend strangely | Home → Game Settings → Avatar → **Avatar Type: R15**, then Play again. |
| "DataStore" warnings in Output | Harmless: progress just isn't saved in Studio. To test saving, publish the place and turn on Game Settings → Security → **Enable Studio Access to API Services**. |
| Everything is silent | Expected for now: sounds need real audio uploads (listed in `docs/PROJECT_STATE.md`). |
