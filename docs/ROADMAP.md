# Development direction (authoritative)
The repository name is historical. The goal is a rich extensible game/work environment built in Luanti. Local functionality is primary; external programs participate optionally. [Environment-first architecture](ENVIRONMENT.md) is authoritative. Neither external computation nor entity construction is required for an ordinary interaction.
The complete earlier design is preserved in [the archive](archive/SLF_Architecture_and_Entity_Compositor.md). Its technical requirements remain research goals; its entity-first project-wide priority is superseded.

## Parallel tracks
| Track | First useful milestone | Later capabilities |
|---|---|---|
| Local game and interaction fabric | Object interaction hooks, local capabilities, contextual forms | Dynamic formspecs, reusable widgets, local scheduling, typed events, custom game/toolbox |
| Host bridge | Authenticated typed calls and discovery | Durable jobs, cancellation, events, subscriptions, permissions per capability |
| IDE workbench | In-game capability browser and invocation | Project trees, editors, code books, run/test/debug controls, structured logs and dashboards |
| External adapters | Read-only selected workspace and example math | Explicitly configured script runners, Prolog worker, NSR/SNN, audio, local APIs and instruments |
| Spatial data | Typed packets and references | FIFO queues, chutes, splitters, conditional routes, registers, provenance, graph compiler |
| Entity compositor | Versioned component/anchor/joint graph | Central blocks, arbitrary fasteners, motors, hydraulic/pneumatic actuators, springs, tendons, articulated physics, dynamic docking |
| Experiments | Observable calls and repeatable tests | Snapshots, replay, alternative worlds, proof/evidence inspection, autonomous reviewed construction |
| Game integration | Standalone mod usable in existing games | Shared capability API, game-specific skins and tools, multiple workspaces |

## Milestones
1. M0: a local player can discover and invoke game-local capabilities without a host; optionally discover and invoke host capabilities through the same workbench. Right-click a workbench node or use a command. No unrestricted shell or arbitrary evaluation.
2. M1: contextual interaction providers, a descriptor-driven formspec renderer, game-local state and event scheduling, bidirectional adapter events, and one local/external interchangeable feedback loop. In parallel, project browsing, revision-checked text editing (opt-in), configured tasks, output and cancellation.
3. M2: persistent SWI-Prolog worker, reviewed code books, external event ingress, typed data routing, reusable interface widgets.
4. M3: entity blueprint editor and graph validation, rigid cluster compilation, mechanical adapter and actuator/sensor contract; development can begin in parallel with M1/M2.
5. M4: compositional spatial programs, nested entities, docking, external neural control, experiment replay and hypothetical world overlays.

## Invariants
- Game security stays enabled; host runs on loopback by default. Multiplayer and remote access require a separate threat model and authorization design.
- Authority is defined per resource. The game owns game-world changes; external programs own designated external state. A future physics backend may own designated simulated poses.
- Examples are not fixed boundaries; plugins can introduce new interaction, data and execution conventions. Game-local execution must not depend on host availability.
- Keep a stable capability contract separate from the game UI, packet transport and physics.
- Code books are data until validated and explicitly authorized; Prolog modules alone are not a sandbox.
- Do not claim physical fidelity, persistence or exactly-once semantics until tested.
- Keep Windows launch and low-memory deployment first-class. Avoid extra services until justified.

## Long-term integration objective
The [spatial IDE contract](SPATIAL_IDE_CONTRACT.md) is a mission-level requirement: enable users to construct bespoke 3D IDEs for arbitrary adapted external projects, using Luanti as memory, interface, abstract machine and physical environment. The four roles are not exclusive categories. Future embodied cognition tests must expose comparable observation/action contracts and reproducible experiment state. All staged implementation remains gated by the [automatic-first test policy](AUTOMATIC_TESTING.md).

## Integrated candidate cadence
Use larger experimental releases with separately reported evidence rather than require one user session per internal layer. LAB-003 combines local contextual interface, typed graph and feedback runtime, physical block views, a retained local/host IDE capability interface, and a first assembly topology compiler. Next integrated increments: persistent application-specific workspace descriptors and bindings; real host graph provider with bounded asynchronous scheduling and event subscriptions; spatial connection rendering and authoring tools; full entity compositor with arbitrary attachment frames and a validated mechanical backend; sensor/actuator experiments. These are open-ended capabilities rather than a fixed vocabulary. Preserve actual test results and don't promote a dependent capability merely because its code exists.

## Spatial OS direction
The [spatial operating environment contract](SPATIAL_OS.md) is mission-level: applications, workspace construction, memory/resources, operations/jobs, abstract machine and physical environment all available from inside the world. PrismPulse is an external application test case, not a new dependency or project focus. Its protocol adapter is optional; future releases generalize provider binding and spatial application construction rather than accumulating isolated desktop workbenches.

## Cumulative development cadence
LAB-004–006 are successive candidate builds; the user may validate all with one playtest and a restart. Offline tests run independently, and runtime evidence is separated per module. Keep moving ahead on independent contracts and features without requiring UI sign-off at each small step. Preserve the earlier pinned release. Next targets: multi-graph project scopes, generated typed app controls, live resource/graph bindings, code-book interpreter and packet provenance, reversible station operations, durable jobs and physical dynamics. Keep the inhabited spatial OS as the unifying design, not a collection of unrelated demos.

## Architecture implementation contract
[Patterns and ownership decisions](ARCHITECTURE_PATTERNS.md) define the target boundaries and acceptance criteria for concurrent work. [LAB-007](BUILD_007.md) adds explicit typed capability panels; next is shared resource binding, station lifecycle and packet execution. Continue independent development without waiting for each visual sign-off, but do not turn missing evidence into a pass.

## LAB-008 packet semantics
Separate synchronous signals from discrete packets and asynchronous jobs. [Packet bench](BUILD_008.md) implements bounded reservation/commit/cancel/provenance and backpressure locally. Next promote its contracts into durable, versioned packet resources with explicit recovery, then connect physical views and external workers. Neither the temporary bench nor the scalar panel renderer is the final universal interface.

## LAB-009: playability and machines
[Player handbook](PLAYER_HANDBOOK.md), [test plan](TEST_LAB_009.md), [future vision](VISION.md). First saved machine design/deployment path, kinematic rooted-tree multi-joint control and composition; starter inventory, crafting, construction blocks and companion. Keep this a general spatial OS, not a vehicle-only project. Next prioritize in-world authoring and measured dynamics, oriented frames, safe ride/docking, richer game materials and world content, durable resource/packet links and native/external process integration. Do not treat the first kinematic backend as a physics solver.

## LAB-013 — discover, construct, investigate
Start with a resumable tutorial and beginner construction, with advanced geometry and editing still available. The cognition bench begins with a compositional, typed sensor-memory-policy-actuator loop and measured sign calibration. Next make component catalogs genuinely extensible, give each body persistent controller slots and sensor contracts, retain intervention/evaluation traces, add reviewed NSR adapter handoff, and develop validated recruitment and temporal scheduling. Separate verified control baselines from exploratory neural research. Do not treat calibration as evidence of neural or structural growth.
