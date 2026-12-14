# Ultimate Macro | TDS

An AutoHotkey v2 macro for Roblox Tower Defense Simulator.

## Run

Double-click `Run.bat`. The bundled `submacros\AutoHotkey64.exe` runs `Main.ahk`, so nothing needs to be installed.

Requirements: Windows 10 or later, Roblox in windowed mode, Windows display scale at 100% (96 DPI).

## Features

- **Main**: run a `.strat` strategy, strategy modifiers, timescale, map selection.
- **Record**: record a strategy live in Roblox with configurable hotkeys.
- **Party**: run several accounts together (see below).
- **Discord**: webhook reports and pings.
- **Settings**: keybinds (click a box and press the key; numpad keys are distinguished from normal keys), delays, VIP server, Already In Game (if the ready button is already on screen when you press Start, Roblox is not restarted, map selection is skipped and the camera is calibrated before readying up) and Override Booth (use the override booth instead of the map board for normal matches). The Hotkeys button also sets the Start/Stop keys (default F1/F2) and the recording hotkeys.
- **Map selection**: normal matches reset, turn the camera 180 degrees right, walk to the board (at most 4 s, watching for the E prompt after 3 s) and read the map once the E prompt is visible. If it is missing the macro votes veto once, then restarts the game and looks again.
- **Abilities**: while recording, Ctrl+A records a `UseAbility("Name")` step (you pick the ability, and the mouse position is kept for aimed abilities such as Airstrike). The key the game uses for each ability is asked once and stored under `[Hotkeys] Ability_<id>`; Call to Arms, Support Caravan, Drop the Beat and Raise the Dead reuse the Settings keys. The game gives no confirmation, so the log says "key sent".
- **Setup**: diagnostics, Fix All, Reset Config and Test All (copies a report to the clipboard). Set your Re-enforcements level (0-10) there; the macro warns when a strategy keeps more towers placed than the limit (40, or 20 with Limitation, plus the level).
- **Focus guard**: before each step the macro brings Roblox to the front and waits for it, so input is only sent to Roblox (`FocusGuard=0` under `[Options]` turns it off).
- **Tools**: standalone Auto Spin, Open Consumables, and Auto Skip tools.

## Party mode

Every account runs its own copy of the macro. The accounts coordinate through the free [ntfy.sh](https://ntfy.sh) relay over HTTPS.

1. On the host, open the Party tab, click **New** to create a Room Code, and click **Copy**.
2. On every account, enter the same Room Code and enable Party Mode.
3. Set your role (Host or Member). On the host, list the members' Roblox usernames under Party Members.
4. Type your own Roblox username into **Your Username**.
5. Optional: once the other accounts have the same code and Party Mode on, click **From Room** on the host to fill Party Members from the accounts in the room. The Party tab shows who is in the room.
6. Press Start on every account.

The Room Code is the only secret. The relay topic and a signing key are both derived from it, and every message is HMAC-SHA256 signed, so a message without the code is ignored. Treat the code like a password and create a new one if it leaks. Messages are only sent when the party state changes, which stays well inside the relay's free limits.

## Files

| Path | Purpose |
| --- | --- |
| `Main.ahk` | GUI and macro logic |
| `lib\PartyNet.ahk` | Party relay client |
| `lib\Party.ahk` | Party flow and Party tab |
| `lib\Record.ahk` | Recording mode |
| `lib\Ability.ahk` | Ability steps and Ctrl+A recording |
| `lib\Guards.ahk` | Focus guard and tower-limit check |
| `lib\Roblox.ahk` | Roblox window helpers |
| `submacros\` | AutoHotkey runtime and standalone tools |
| `Resources\` | Images used for on-screen detection |
| `Strategies\` | Strategy files |

Settings are stored in `%APPDATA%\Ultimate_Macro`.
