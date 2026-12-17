# Claude ↔ Roblox Studio (Studio MCP)

Roblox Studio has a **built-in MCP server** (the old standalone `Roblox/studio-rust-mcp-server`
was archived in April 2026; do not install it). Official doc: <https://create.roblox.com/docs/studio/mcp>.

## Setup (Windows, Claude desktop app)
1. Close the Claude app. Open Roblox Studio and open the Cold Wars place.
2. Open **Assistant** (toolbar) → **…** → **Manage MCP Servers** → turn on **Enable Studio as MCP server**.
3. Same **…** menu → **Settings** → **MCP Servers** → **Quick connect** → turn on **Claude Desktop**.
4. Start the Claude app again. In a chat, the tools menu under the prompt box should list **Roblox_Studio**.
5. Check: Studio's **Manage MCP Servers** shows a green dot with "1 connected client".

Manual fallback (only if quick connect does not list Claude Desktop): Claude app → Settings →
Developer → Edit Config, add inside `"mcpServers"`:
```json
"Roblox_Studio": { "command": "cmd.exe", "args": ["/c", "%LOCALAPPDATA%\\Roblox\\mcp.bat"] }
```

## How it fits with Rojo (the rule)
Rojo syncs **one way: repo files → Studio**. It owns `ReplicatedStorage.Shared`,
`ServerScriptService.Server`, `StarterPlayer.StarterPlayerScripts.Client` and the properties in
`default.project.json`. Anything Claude changes in those places *inside Studio* is overwritten on
the next file save and never reaches GitHub.

| Use Studio MCP for | Never use Studio MCP for |
|---|---|
| Playtests (`start_stop_play`), reading the Output (`get_console_output`), screenshots (`screen_capture`), driving a test character | Editing Rojo-synced scripts (`multi_edit` on Shared/Server/Client) |
| Inspecting the live game tree (`search_game_tree`, `inspect_instance`) | Changing properties set in `default.project.json` |
| One-off `execute_luau` checks and experiments (tuning a Config value live to find a number) | Publishing |
| Importing assets / meshes into `ReplicatedStorage.Assets` (not Rojo-managed; record ids in PROJECT_STATE) | |

Code and Config changes always go into the repo files (`src/...`), get committed, and Rojo pushes
them into Studio. A value found by live tuning is then written into `src/shared/Config/*`.
Keep `rojo serve` running while Claude works in Studio so the place always matches the repo.
