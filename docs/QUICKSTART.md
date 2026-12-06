# Early game-first prototype quickstart

## Game-only mode
Install the `luanti/luanti_ide` mod into an installed Luanti game's user mods directory and enable it for a trusted local world. No Python or network settings are needed for game-local functions.

Open `/ide`. Choose **Game catalog** or **Run in game** (the example math.add should return 5). To test object interaction, use creative inventory or an authorized `/giveme luanti_ide:workbench`, place the prototype node, and right-click it. The node uses a placeholder texture; no recipe is provided. This is a mod prototype, not yet the standalone custom game.

## Optional host mode
Requires Python 3.10+ and an installed Luanti game. No pip packages required.
1. Clone/download the repository. In PowerShell at its root, generate a random token: `$env:LUANTI_IDE_TOKEN = [guid]::NewGuid().ToString('N')`. Display it locally using `$env:LUANTI_IDE_TOKEN`.
2. Start the host: `python -m bridge.server` (or `py -3 -m bridge.server`). To enable read-only workspace browsing add `--workspace "C:\path\to\a\non-sensitive-project"`. Keep this terminal open.
3. Copy the folder `luanti/luanti_ide` into Luanti's user mods directory. Enable it for a local world using any installed game.
4. Edit the Luanti server configuration (luanti.conf). Preserve existing secure.http_mods entries and add luanti_ide. Set luanti_ide.token to the generated token and luanti_ide.port to 8765. Keep secure.enable_security enabled. Do not share this config. Restart the world.
5. In singleplayer enter /ide. Host catalog shows the host catalog. Run on host invokes the default math.add with {"a":2,"b":3}; the response should be 5. Try core.echo with {"message":"hello"}.
6. If enabled, invoke workspace.list with {"path":"."}, or workspace.read with {"path":"README.md"}.
7. Stop the bridge with Ctrl+C and verify the workbench reports a host error instead of hanging the game.

Tests: `python -m unittest discover -s tests -v`. The initial prototype needs an actual Luanti runtime smoke test; automated tests cover only Python.
Do not enable on a public server. Access is gated by the luanti_ide_access privilege; host token is shared by authorized game-side users, not per player. Only use a trusted local world and trusted mods. M0 does not persist results or retry invocations.

Trusted mods can register short game-local functions with `luanti_ide.register_capability(name, {description=..., input=...}, handler)` and open the workbench from an object interaction using `luanti_ide.open_workbench(player_name, context)`. Add `luanti_ide` as a dependency to the integrating mod. Handlers run on the game thread and must be bounded and return JSON-compatible data. Do not expose arbitrary untrusted code through this API.
