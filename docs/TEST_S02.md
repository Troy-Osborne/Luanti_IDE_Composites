# S02-001 candidate — contextual interfaces
**Not the current accepted build.** Install only after reviewing S01-002 evidence. Main remains the S01 playtest. This branch is the next implementation candidate, not a validated release. Preserve the existing IDE-001 world and back it up before changing the game. No external service required.

## Implementation
A trusted provider registry validates declarative descriptors and opens one-use interaction tickets tied to object identity, actor and state revision. A reusable formspec renderer escapes text, creates controls, and maps submissions to inert requests. The provider authorizes and rechecks the current revision before mutation. Memory and counter interfaces use the same persisted node object operations, but expose different controls. They are two interface providers over one storage class, not a general entity model. The earlier primary object is untouched. This prototype accepts only trusted local registration, not arbitrary external descriptors.

The automatic suite uses temporary real nodes, exercises renderer and provider dispatch, validates stale and replay rejection, invalid values, independent state, and removes its fixtures. S00/S01 regressions still run. Two labelled demo blocks are placed in clear space and retained for the human check. If existing demo locations are unavailable, report the problem; do not delete the world.

## Human test (after S01 gate)
Boot the same world. Let automatic suites complete. Right-click the memory and counter demo blocks indicated in chat, press Confirm interface on each if readable. If needed /labinterfaces repeats locations. Close Luanti normally, return debug.txt. No data entry or manual backend testing required. Expected automatic S02: 8/8; S00/S01 independent summaries; manual memory/counter confirmations separate. A failure or pending check does not pass the gate.

## Deferred
Persistent binding registry, arbitrary object providers, high-rate signals, full descriptor version migration, external data descriptors, automatic UI generation from applications, real-time dynamic refresh and assistance preference persistence remain future increments. The example providers are not a fixed vocabulary. No S03 code is loaded.
