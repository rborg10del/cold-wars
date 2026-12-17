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
   Copy the line for your computer into the terminal and press Enter:
   - Windows:
     `Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression`
   - Mac:
     `curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash`

   Then **close the terminal and open a new one** (so it notices the new tool).

4. **Download the game code.**
   - If you have git: `git clone https://github.com/rborg10del/cold-wars.git`
   - If not: on the GitHub page click the green **Code** button → **Download ZIP**, and unzip it.

   Then move the terminal into that folder: type `cd ` (with a space), drag the folder onto
   the terminal window, and press Enter.

5. **Install the project tools:** `rokit install`
   (Say yes if it asks to trust the tools.) Check it worked: `rojo --version` should print `Rojo 7.4.4`.

6. **Install the Rojo plugin into Studio:** `rojo plugin install`
   Then close and reopen Studio. You should now see a **Rojo** button on Studio's **Plugins** tab.

## Part 2: every time you want to play

7. In the terminal, inside the game folder, get the newest code and start Rojo:
   ```
   git pull
   rojo serve
   ```
   (Downloaded the ZIP instead of using git? Download a fresh ZIP to get updates.)
   Leave this terminal open; it should say it is listening on port 34872.

8. In Studio, create a new **Baseplate** place (File → New, or the Baseplate tile).
   In the Explorer panel on the right, delete the **Baseplate** part and **SpawnLocation**
   under Workspace if they are there. The game builds its own world.

9. **Connect:** Plugins tab → **Rojo** → **Connect**. A small Rojo window shows "Connected".
   Studio now has all the game's scripts.

10. **Turn on the Output window:** View tab → **Output**. This is where errors appear.

11. **Press Play** (the big ▶ button, or F5). In Output you should see:
    `[ColdWars] server started`, `[ColdWars] client started` and `loaded map The Artery`.

12. **Save the place** (File → Save to File, e.g. `ColdWars.rbxl`) so next time you can just
    open it and do steps 7, 9 and 11.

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
| `rojo` is "not recognized" / "command not found" | Close and reopen the terminal after step 3, then run `rokit install` again inside the game folder. |
| No Rojo button in Studio | Run `rojo plugin install` again and restart Studio. |
| Rojo says it can't connect | Make sure `rojo serve` is still running in the terminal (step 7). |
| Characters look like blocky default avatars, or arms/legs bend strangely | Home → Game Settings → Avatar → **Avatar Type: R15**, then Play again. |
| "DataStore" warnings in Output | Harmless: progress just isn't saved in Studio. To test saving, publish the place and turn on Game Settings → Security → **Enable Studio Access to API Services**. |
| Everything is silent | Expected for now: sounds need real audio uploads (listed in `docs/PROJECT_STATE.md`). |
