# S01-001 — identity and persistence (two short sessions)
S00 passed on Luanti 5.17.0 on 2026-12-08: all 8 checks and normal shutdown. Keep the existing IDE-S00 world. Do not delete it. Update the game directory only; no Python or bridge.
Use the pinned S01 bundle. The updater is untested on Windows; manual replacement of the game directory after backing it up outside games is an alternative. The existing world's data must remain untouched.

## Session A — prepare
1. Boot the SAME IDE-S00 world. Optional regression: /labtest, right-click cyan station, press Run interaction test, /labtest report. The boot should show previous_click_count=1 (or more if you repeated the S00 test).
2. Look horizontally into empty space; /labobject creates a gold memory block. Right-click it.
3. Type abc in the value field, press Save. Expect explanation and unchanged value.
4. Enter 42 and Save. Reopen the SAME gold block. Expect identity unchanged, value 42, revision 1 (assuming no other edits).
5. Close the form. /labobject report. Expect prepare PASS (5/5); restart INCOMPLETE is normal. Exit normally. Copy debug.txt as S01-A.txt before reopening if convenient.

## Session B — prove persistence
1. Reopen the SAME world. Wait for terrain. Type /labobject verify. Expect restored identity, revision and value. If area unloaded, approach the indicated coordinates and retry.
2. Type /labobject (without new) to locate existing primary; it must not create a duplicate. Look toward a different clear space and type /labobject new. Expect a second gold block with a distinct identity.
3. Optional independent exploration: right-click second block, press Help / Why, change its value to any valid number. Do not edit the primary checkpoint until verification is done.
4. /labobject report. Expect restart PASS (3/3); prepare INCOMPLETE is normal in this new session. Exit normally, send debug.txt (and S01-A.txt if copied). Both S01 sessions are required for the full gate. Logs can contain older runs; keep them.
5. Tell us if instructions were clear, form displayed properly, and whether you could recover from the invalid value.

If any step fails, send the log rather than deleting the world or modifying storage. S01 tests one node-backed object class, not a general entity graph, crash-safe persistence or dynamic forms framework. No claim of S01 runtime validation until both logs reviewed.
