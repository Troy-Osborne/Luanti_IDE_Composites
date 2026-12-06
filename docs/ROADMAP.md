# Development direction (authoritative)
The repository name is historical. The primary purpose is to use Luanti games as an IDE for the outside system. No subsystem is required to construct a physical composite before interacting with the host.
The complete earlier design is preserved in [the archive](archive/SLF_Architecture_and_Entity_Compositor.md). Its technical requirements remain research goals; its entity-first project-wide priority is superseded.

## Parallel tracks
| Track | First useful milestone | Later capabilities |
|---|---|---|
| Host bridge | Authenticated typed calls and discovery | Durable jobs, cancellation, events, subscriptions, permissions per capability |
| IDE workbench | In-game capability browser and invocation | Project trees, editors, code books, run/test/debug controls, structured logs and dashboards |
| External adapters | Read-only selected workspace and example math | Explicitly configured script runners, Prolog worker, NSR/SNN, audio, local APIs and instruments |
| Spatial data | Typed packets and references | FIFO queues, chutes, splitters, conditional routes, registers, provenance, graph compiler |
| Entity compositor | Versioned component/anchor/joint graph | Central blocks, arbitrary fasteners, motors, hydraulic/pneumatic actuators, springs, tendons, articulated physics, dynamic docking |
| Experiments | Observable calls and repeatable tests | Snapshots, replay, alternative worlds, proof/evidence inspection, autonomous reviewed construction |
| Game integration | Standalone mod usable in existing games | Shared capability API, game-specific skins and tools, multiple workspaces |

## Milestones
1. M0: a local player can discover and invoke host capabilities from a form; failures are displayed. No unrestricted shell or arbitrary evaluation.
2. M1: real project browsing, text editing via revision-checked writes (opt-in), run configured tasks, stream output, cancel jobs, and reconnect without duplicate effects.
3. M2: persistent SWI-Prolog worker, reviewed code books, external event ingress, typed data routing, reusable interface widgets.
4. M3: entity blueprint editor and graph validation, rigid cluster compilation, mechanical adapter and actuator/sensor contract; development can begin in parallel with M1/M2.
5. M4: compositional spatial programs, nested entities, docking, external neural control, experiment replay and hypothetical world overlays.

## Invariants
- Game security stays enabled; host runs on loopback by default. Multiplayer and remote access require a separate threat model and authorization design.
- The host is authoritative for external operations, the game for terrain and ordinary inventory; a future physics backend owns simulated poses.
- Keep a stable capability contract separate from the game UI, packet transport and physics.
- Code books are data until validated and explicitly authorized; Prolog modules alone are not a sandbox.
- Do not claim physical fidelity, persistence or exactly-once semantics until tested.
- Keep Windows launch and low-memory deployment first-class. Avoid extra services until justified.
