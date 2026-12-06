# M0 quickstart (Windows)
Requires Python 3.10+ and an installed Luanti game. No pip packages required.
1. Clone/download the repository. In PowerShell at its root, generate a random token: `$env:LUANTI_IDE_TOKEN = [guid]::NewGuid().ToString('N')`. Display it locally using `$env:LUANTI_IDE_TOKEN`.
2. Start the host: `python -m bridge.server` (or `py -3 -m bridge.server`). To enable read-only workspace browsing add `--workspace "C:\path\to\a\non-sensitive-project"`. Keep this terminal open.
3. Copy the folder `luanti/luanti_ide` into Luanti's user mods directory. Enable it for a local world using any installed game.
4. Edit the Luanti server configuration (luanti.conf). Preserve existing secure.http_mods entries and add luanti_ide. Set luanti_ide.token to the generated token and luanti_ide.port to 8765. Keep secure.enable_security enabled. Do not share this config. Restart the world.
5. In singleplayer enter /ide. Discover shows the host catalog. Invoke the default math.add with {"a":2,"b":3}; the response should be 5. Try core.echo with {"message":"hello"}.
6. If enabled, invoke workspace.list with {"path":"."}, or workspace.read with {"path":"README.md"}.
7. Stop the bridge with Ctrl+C and verify the workbench reports a host error instead of hanging the game.

Tests: `python -m unittest discover -s tests -v`. The initial prototype needs an actual Luanti runtime smoke test; automated tests cover only Python.
Do not enable on a public server. Access is gated by the luanti_ide_access privilege; host token is shared by authorized game-side users, not per player. Only use a trusted local world and trusted mods. M0 does not persist results or retry invocations.
