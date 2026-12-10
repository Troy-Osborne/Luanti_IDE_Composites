# LAB-018 — Fieldwork and accumulated evidence

Previous candidate: [LAB-017](https://github.com/Troy-Osborne/Luanti_IDE_Composites/archive/a6db43e81697819a0f1ab3d6ce29f160f00b9943.zip). Back up worlds, close Luanti, extract and run Update_Lab.bat. No additional dependency or change to existing machine records; one new independent archive key.

## Demonstrate
1. Follow [LAB-017](TEST_LAB_017.md) to deploy or reconnect the three-body HQ in a clear flat area. Use /hq.
2. Select Allocate survey offers. Alpha and Beta's initial positions generate two offered goals 1.5 and 2 nodes ahead respectively. The local allocator compares both possible assignments and picks the lowest feasible estimated total action count; only same-height goals between .5 and 3 nodes away are eligible. It is a central deterministic matcher, not independent bidding agents or an emergent swarm. The usual initial formation permits only each scout's own lane.
3. Watch the scouts move. After arrival, up to five actual loaded terrain cells just below each body envelope are read: centre, left/right, forward/back in world axes. Protected, unloaded or ignore cells are explicitly unavailable. Air is a valid observed result. These are small samples, not a terrain map or proof of navigability.
4. /hqarchive (also Field archive from /hq) displays the latest eight reports and retained outcome counts for the connected HQ. Confirm terminal status, estimated and actual confirmed action counts, and samples. Try another round only if both scouts are still within range and have clear space.
5. Exit/restart, reconnect the same saved fleet, inspect the archive. Mission execution never resumes automatically. Previous logs remain separate; LAB-017 reports are not retroactively imported. The archive retains the latest 64 terminal reports across the world and counts evictions. A packed HQ's report is retained until evicted but has no browsing UI once the body is gone.
6. /labstatus shows FIELDWORK. On a disposable world you can test blocked motion, /hqstop, or manual intervention and inspect failure/cancellation. Archive errors are surfaced, and corrupt persisted data is preserved rather than overwritten. An archive write failure cannot roll back already applied movement.

## Evidence
13/13 standalone fieldwork assertions passed under texlua. The exact source blob is 77682e7900ed916a538585c1c3496651c44a9605; drive ec420bd3223d3350092ac117c5c264294ac54b1f. Reproduce with texlua tests/test_fieldwork.lua. New engine JSON checks are defined but not executed here. Actual formation, terrain sampling, UI, storage restart and installer need engine playtest. No claim of NSR integration, a real market or emergent coordination.

See [headquarters contracts](HEADQUARTERS.md) and [fieldwork design](FIELDWORK.md).
