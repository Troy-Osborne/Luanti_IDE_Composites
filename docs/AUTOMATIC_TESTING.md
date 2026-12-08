# Automatic-first test policy
All machine-verifiable tests run automatically, preferably on each local test-world boot, with prior stage regressions retained. The same production operations must be exercised; do not duplicate logic just to make tests pass. A server callback or simulated submission cannot prove a human saw, understood or could reach a formspec.

## Test categories
- Automatic pure logic, validation, identity, state transitions, isolation, serialization, timers, event ordering, protocol and resource checks.
- Automatic engine integration on disposable fixtures, without overwriting user nodes or changing their projects. Keep a specifically identified persistence fixture only when a later boot must verify it. Log cleanup; never treat an unloaded node as missing or a skipped test as passed.
- Human-only: find/reach the real interface, observe rendering and readability, complete a meaningful real input action, notice unexpected movement/lag or confusing help. Keep these requests minimal; once tested, ordinary regressions need not repeat human interaction unless UI changed.
- Restart tests require distinct real server sessions. Save checkpoints before shutdown; compare after restart. Never simulate reboot and count it as persistence evidence. Normal shutdown is not crash-safety.
- Later external services: start only when the relevant layer requires them and permission is given. Automate protocol checks; report unavailable services as pending, not PASS.

Each report must identify build, session, stage, test, result, and reason for pending/failure. Human evidence is separate from automated pass counts. Runtime results are pending until logs received. Avoid repeated tasks or command sequences for the tester. A unified summary and help entry point should evolve as layers mature. Maintain a bounded runtime budget and preserve user state.

## S01-002 current scope
S00 automatically checks lifecycle, temporary station creation/removal and a separate diagnostic counter. It does not fake right-click or formspec input. S01 automatically exercises actual shared node create/edit functions, invalid input, saved revision, readback, no-op revision, stale edit rejection, distinct IDs, state isolation, checkpoint comparison and cleanup. Existing user checkpoint is read-only. A new world without a prior checkpoint retains a dedicated fixture and reports restart pending. Only the real formspec confirmation is requested. The general cross-stage test registry and automated headless launcher remain future work. 
