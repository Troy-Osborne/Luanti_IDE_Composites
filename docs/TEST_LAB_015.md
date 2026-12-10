# LAB-015 — Persistent cognitive checkpoints
Cumulative build. Previous pin: 6d0193612a6d082e19fb4cd09e8bbc6f938bfe16. Back up the world before updating. No additional dependencies. Prior save keys remain unchanged; the new archive uses an independent mod-storage key.

## Morning playtest
1. Follow TEST_LAB_014.md for the tutorial, guided construction and nursery.
2. Build or select a nearby machine. In /cognition, enable Reverse steering, Probe turn twice, Recruit from evidence, Save mind.
3. Reset memory: this clears only working memory. Restore saved should recover the selected recipe, intervention and two observations. Set a new target before stepping.
4. Exit and reopen the same world. Select that same nearby body in /cognition. Its valid saved checkpoint should load automatically. A different body must not inherit its memory. No automatic movement or target restoration.
5. /labstatus reports MIND_ARCHIVE, including two engine JSON codec checks and saved archive validity; send debug.txt after exploration.

## Contract and limits
Explicit save retains a typed recipe, calibration counts, experimental steering mapping, body/design identity and observed body revision. No arbitrary executable code or target is persisted. Restores require matching identity and a current revision at least as new as the checkpoint. Pose can change between saves. Reset working memory then Save mind replaces the old checkpoint deliberately. Maximum 64 saved bodies per world; packed/deleted bodies are not automatically pruned in this increment. The standalone remove operation has no player UI yet. Invalid saved archive disables writes and preserves original data. A failed/uncertain storage write stops further archive writes. Runtime storage and restart behavior remain to be tested in Luanti. The model is a conventional adaptive baseline, not live NSR.

## Evidence
12/12 standalone archive assertions executed under texlua against the exact cognition, composite and drive sources. Archive blob 68db56ce9133520ee26f13894c9a64d9e5aa143b. Reproduce with texlua tests/test_mind_archive.lua. Existing LAB-014 evidence still applies only to its tested model sources. New formspec, JSON checks, machine binding and installer unverified in engine.

## Next
Make learned recipes transferable with explicit compatibility and provenance checks, retain full training traces, support experimental perturbation schedules and supervised NSR controller proposals. Persistent checkpoints are a first step toward cumulative cognitive development, not autonomous structural growth.
