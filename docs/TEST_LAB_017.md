# LAB-017 — Mobile headquarters
**Cumulative showcase candidate.** Previous pinned game: [LAB-016](https://github.com/Troy-Osborne/Luanti_IDE_Composites/archive/521faf57e4e9c7908521c5217ca9d385ac120d60.zip). Back up worlds, close Luanti, extract this bundle and run Update_Lab.bat (Install_Lab.bat for a fresh game). No new dependency or save format.

## First demonstration
1. Use a fresh disposable flat singleplayer world, or ensure three free machine slots (four maximum). For existing machines, pack unwanted instances via /machines; designs are retained. Stand on level ground with roughly 15 x 15 nodes of unobstructed space and look horizontally. Release /pilot off.
2. Open /hq (or Landship headquarters on /os). Click Deploy headquarters fleet. Three named bodies should appear: a 15-part landship and two 9-part survey skiffs. Orientation snaps to the closest cardinal direction. The formation is validated before a single logical storage commit; projection may be pending. If blocked, no fleet is committed. Move to clear terrain and retry.
3. Right-click the HQ landship or /hq. Dispatch both scouts. The panel closes. Watch two scouts move in turn towards separate goals two nodes ahead. They run local conventional feedback controllers, at most one movement per half-second across the fleet, up to 24 actions per scout, with a 45-second deadline. Stay within 12 nodes. No key hold is required after explicit dispatch. /hqstop cancels; leaving, active pilot, HQ movement or expiry cancels pending missions.
4. /hq, Refresh. Observe body roster, result, remaining distance and movement counts. Arrival means within .4 nodes in the horizontal plane. Failure, cancellation and blocked motion are not success. Reports reflect confirmed kinematic state, not terrain scans or physics.
5. Try /fleet and /cognition separately; they still use the original machine system. The landship right-click opens HQ; advanced machine controls are still at /machines or /fleet. Do not manually move scouts during an assignment unless you want to test stale-revision rejection.
6. Restart normally, rejoin, approach the saved fleet and choose Reconnect saved fleet. Bodies persist under existing machine storage; assignments/results are session-local and never auto-resume. The log retains reported outcomes. /labstatus shows HEADQUARTERS tests.

## Evidence
10/10 standalone mission-model assertions and 4/4 orientation trials passed under texlua with exact model/drive blobs verified: mission bd89307ec06f415a211fcae7366523f354f6d1f9; drive ec420bd3223d3350092ac117c5c264294ac54b1f. Reproduce with texlua tests/test_missions.lua. Engine deployment, obstruction and actual callbacks, Windows installer and GUI remain unverified. Try the candidate before relying on it for a demonstration.

[Headquarters design and interoperability](HEADQUARTERS.md) · [Fleet gallery](TEST_LAB_016.md) · [Earlier cognition](TEST_LAB_015.md).
