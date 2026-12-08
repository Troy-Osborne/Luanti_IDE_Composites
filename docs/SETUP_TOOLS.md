# Windows setup tools (initial prototype, runtime validation pending)

These utilities are independent of the S00 game. They do not install Luanti itself. They use Windows PowerShell 5.1+ and do not require Python, administrator access, pip or a network connection. The batch wrappers use execution-policy bypass only for their own PowerShell process; they do not change system policy. Run only a trusted repository bundle. If organization policy blocks a script, do not circumvent it.

| Action | File | Behaviour |
|---|---|---|
| Fresh install | Install_Lab.bat | Copy this bundle's game into the selected user data directory; refuse a different existing game |
| Update | Update_Lab.bat | From a newly extracted intended release, back up the installed game, stage and verify replacement |
| Repair | Repair_Lab.bat | Read prior setup log, explain likely failure phase, check source and installed files, offer restoration from this bundle |
| Diagnose | Diagnose_Lab.bat | Read prior log and compare source/installed files without changing game files |

## Normal workflow
1. Download a trusted, preferably pinned repository ZIP, extract it completely.
2. In Luanti About, choose Open User Data Directory and note the exact path. Close Luanti.
3. Double-click the appropriate batch file in the extracted repository. Choose the exact directory (portable installations can differ). Review the target and type YES only if correct.
4. Reopen Luanti and run the playtest for the intended build.

The updater is deliberately offline/bundle-based. It does not silently download or upgrade a test version. To update, download the explicitly intended newer bundle and run its updater. Repair can restore an older bundle: verify its build before confirming.

Every replacement is staged and checked against the supplied source using file inventory and SHA-256. This detects copy discrepancies, not source authenticity. The source bundle must be trusted; there is no signed release manifest yet. The current source requirements cover the S00 files. Future releases must update the build identifier and requirements.

Setup checks for recognized running Luanti processes; close the game yourself first, including unusual/renamed executables. It refuses junctions/symlinks in managed directories. It preserves worlds, engine, configuration and other games. Existing game files (including modifications) are backed up outside the games directory, under luanti_ide_lab_setup. No automatic cleanup of backups. Replacement is staged on the same volume, but not an atomic OS transaction; interruptions may require manual recovery. If automatic rollback fails, preserve the reported backup and return the log.

## Logs and diagnosis
Logs: %LOCALAPPDATA%\LuantiIDE\setup-logs\*.jsonl. Each invocation displays its exact log path. These logs contain local paths and exception messages but no intended tokens or file contents. Redact unrelated personal details if sharing. On install failure, send the latest setup log; on game failure send debug.txt as specified in TEST_S00.md.

Repair diagnoses by the last recorded failure phase and actual installed-vs-source file comparison. It cannot infer arbitrary engine errors, recover damaged worlds, or guarantee that a previous log refers to the currently selected directory. It never executes commands or uses paths from that log. If a prior log belongs to another install, treat its diagnosis only as context. Repair is not an engine debugger. It does not automatically apply changes.

## Separate setup test (after current S00 playtest)
Do not run update/repair during S00. Create an empty temporary directory (not your real Luanti directory), select it explicitly in these tools, and run:
1. Install, confirm; expect success and game.conf under games/luanti_ide_lab.
2. Install again; expect no-op, matching files.
3. Add a disposable text file to the test game; Diagnose should report difference without changing it.
4. Repair, decline confirmation; verify the disposable file is unchanged.
5. Repair, confirm; verify the disposable file is retained in backup, and the installed tree matches the bundle.
6. Update against the identical source; expect no-op. With a modified test file, confirm update and verify backup.
7. Select an invalid directory; expect failure log; run Diagnose/Repair to see the previous phase explanation.
8. With Luanti running, attempt a non-no-op repair in the temporary directory; expect refusal before writes to the game.

Send setup logs for any failure. These tests are planned acceptance tests, not recorded results.
