# S00-001 — first playable test
Status: implementation prepared; Luanti runtime validation pending. Use a fresh local singleplayer test world. Do not enable unrelated mods or the external bridge.

## Install once
1. Download/extract the repository ZIP from GitHub.
2. In Luanti's About tab choose Open User Data Directory. Close Luanti.
3. In that directory create a games folder if needed. Copy the repository folder games/luanti_ide_lab into it, so games/luanti_ide_lab/game.conf exists. Do not copy the entire repository into games.
4. Reopen Luanti. Select Luanti IDE Lab in the game selector and create a fresh world named IDE-S00. Select flat if asked. Leave Host Server off; singleplayer automatically starts a local integrated server. No Python, Prolog, pip, token, ContentDB game or configuration edits are required.

## Run in this order
1. Play IDE-S00. Let terrain load and look horizontally at empty space. Expect plain grey ground and a chat prompt.
2. Open chat (T by default), type /labtest and Enter. Expect a cyan station about three nodes ahead. If told to retry, wait for terrain or aim at clear space and repeat.
3. Right-click the cyan block. A test form should show a Run interaction test button and saved click count.
4. Click Run interaction test once. Expect the form to close and a chat message confirming recording.
5. Type /labtest report. Expect PASS (8/8); if not, send the exact result anyway.
6. Esc -> Exit to Menu, then close Luanti normally. Do not relaunch until the log has been copied.

## Send back
Attach Luanti's debug.txt (usually in the user data directory or near bin on portable Windows installations). If you cannot find it, search the Luanti folder for debug.txt. You may instead send the section from [IDE-LAB] boot to shutdown plus adjacent warnings/errors; on crash send the tail including the crash. Redact unrelated private paths or identifiers if necessary; do not remove the IDE-LAB events or engine error details. No token is required in S00.

Tell me only observations not captured by the log: whether terrain rendered, movement felt usable, the cyan block was visible and the form opened correctly. If the game fails to appear in the menu, report that and the engine version from About.

## Expected evidence
All records contain build, session, monotonic sequence and event. The boot includes engine version, mapgen, boot count and previously saved clicks. Eight test checks:
mods_loaded, storage_roundtrip, player_join, timer, station_ready, rightclick, form_submit, counter_write.
The report and shutdown contain counts, missing/failing checks, globalstep count, accumulated simulated seconds, max step, saved click count. This is not a benchmark; we will inspect timing before deciding thresholds.
A PASS is provisional until the log shows a normal shutdown and no relevant engine error. Persistence across restart is deliberately S01, not claimed by the S00 same-session storage check.

## Troubleshooting
- Game missing: check the folder nesting and restart Luanti.
- If the game crashes before its boot marker, send the raw debug.txt and version.
- If the station cannot spawn, look horizontally into empty space, wait and retry.
- If no form appears or it cannot be clicked, report exactly what happened and exit.
- Do not edit game files or disable security to fix issues; send the evidence first.
