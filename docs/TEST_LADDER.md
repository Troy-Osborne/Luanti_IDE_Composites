# Gated development and testing
The user boots the custom Luanti game, performs a short in-game sequence, exits normally, and returns the debug log. Every future build must extend the diagnostic harness with versioned test IDs and summaries. Do not require Python or external services until their own test layer. Preserve all preceding checks, and never declare an unrun layer passed.

## Ordered layers (S00 validated; S01 implemented, awaiting playtest; later stages planned)
| Stage | Capability | Test actions | Evidence / gate |
|---|---|---|---|
| S00 | Standalone game boot and interaction | Create local world; run station; click test; report; close | 8 checks, shutdown marker, engine errors, tick statistics |
| S01 | State, identity and persistence | Reopen same world; create/edit/reopen object; restart | Stable IDs, restored state and expected revisions, no duplicate instances |
| S02 | Interaction registry and contextual dynamic forms | Right-click two different objects, change a field, switch object, close | Correct provider, render/action IDs, validation and stale-form handling |
| S03 | Local events and feedback scheduling | Connect generator to counter; pause/resume; step | Ordered events, bounded queues, expected counts, no busy loop |
| S04 | Typed data and connection contracts | Link compatible and incompatible ports; inspect value | Correct type conversion, rejected mismatch, provenance |
| S05 | Optional external bridge | Run local baseline; connect host; repeat; stop host | Equivalent results within contract, timeouts and local operation |
| S06 | External event ingress | Close UI, inject host event; reconnect | State update with UI closed, deduplication, authorization |
| S07 | Extension/toolbox | Install simple new object/widget/provider | No core change needed, discoverability, help and error handling |
| S08 | Constructor foundation | Create core, attach blocks, save/reload, detach | Stable component/anchor IDs, graph validation, undo/redo |
| S09 | Articulated motion | Add hinge, motor, piston, set limits | Valid transforms, actuator feedback, timing and safe constraints |
| S10 | Project workstations and scientific integrations | Inspect files, run configured task, view live data | Permission enforcement, job lifecycle, traceable results |
| S11+ | Mixed systems and stress | Connect entities, local/external controllers, arbitrary new tools | Reproducible integrated loops, measured resource use |

The order is a dependency ladder, not a fixed definition of the game. S08 can be developed on a separate branch after S01/S02; S05 is not a prerequisite for a local compositor. Later features remain specifications until the relevant dependencies are tested.

## Evidence policy
- Build and session IDs, ordered events, expected test IDs and result status; retain crash logs even if summary is absent.
- An incomplete or missing check is not a pass. A shutdown record means the callback executed, not that all OS-level persistence is guaranteed.
- Every test asks for one small set of user observations that the log cannot prove.
- Performance measurements are diagnostic, not pass thresholds until baseline data exists.
- The next stage is authorized for development after reviewing the previous stage's results and resolving relevant defects.
- The current prototype mod and original architecture are retained; only the standalone game foundation is part of S00.

## Cross-cutting UX and setup gates
Every stage after S00 must satisfy the [user experience contract](UX_CONTRACT.md), including a happy path, a valid off-path exploration and error recovery. Setup tooling is a parallel track; test in a disposable user-data directory per [setup guide](SETUP_TOOLS.md). Freeze the current game build while the user is testing it. S00 passed; S01 is the next test.

## Automatic-first gate
[Automatic test policy](AUTOMATIC_TESTING.md) supersedes manual sequences wherever a check is machine-verifiable. Every build runs available prior-stage regressions automatically. Human confirmation is restricted to actual reachability, usability and observations not derivable from logs. S01-001 partial evidence is recorded; S01-002 awaits runtime validation.

## Integrated release policy
S01-002 validated; see evidence/S01-002.md. Subsequent development may combine multiple dependency layers in a single candidate, with independent machine-verifiable suites and separate human reachability confirmations. Never infer a dependent gate from a failed or pending prerequisite. Freeze a known test commit rather than forcing a download for every minor change. See TEST_LAB_003.md.
