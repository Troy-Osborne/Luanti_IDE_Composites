# Spatial Logic Fabric (SLF)
## Architecture, entity constructor and development roadmap

**Document status:** Proposed architecture / development baseline  
**Revision:** 0.2  
**Date:** 2026-12-03  
**Primary platform:** Luanti, Python, SWI-Prolog; Windows-first deployment

> **Primary project requirement:** The entity constructor/compositor is the most important eventual feature. Every entity has at least one central block and may have an arbitrary number of components connected by fasteners, motors, hydraulic actuators or other mechanical connections, subject to runtime resource limits. All other capabilities should be designed to support this foundation.

This document consolidates the initial spatial computing architecture and the subsequent entity-first revision. It specifies a proposed implementation, not an account of completed or benchmarked software.

## 1. Vision and scope

SLF is a three-dimensional construction, computing and experimentation environment. Users construct physical entities and computational systems from reusable components, inspect their structure, connect controllers, simulate their behaviour and export them as declarative models. A vehicle, robotic arm, articulated organism, factory machine, mobile computer and dynamic collective should share one entity representation rather than being separately hardcoded object classes.

Three construction modes should converge on the same blueprint format:

- **Manual:** place, transform and fasten components in a spatial editor.
- **Declarative:** describe components, connections, constraints and controllers in structured data or a symbolic language.
- **Autonomous:** an authorized controller proposes or performs construction operations using available parts and validated capabilities.

A user should eventually be able to build a body in Luanti, inspect it in Prolog, control it from Python or a spiking neural network, alter its anatomy programmatically and reconstruct it without losing its identity or provenance.

## 2. Architecture and authority boundaries

```mermaid
flowchart TD
    L[Luanti: construction, rendering, interaction] <-->|Revisioned events and commands| R[Python runtime: scheduler, state, persistence]
    R <--> C[Entity compositor and compiler]
    C <--> P[Physics adapter: articulated bodies and constraints]
    R <--> S[SWI-Prolog: contracts, rules, reasoning]
    R <--> X[External adapters: NSR, SNN, applications, sensors]
    C --> V[Visual, mechanical, control and symbolic models]
```

| Layer | Responsibility |
|---|---|
| Luanti | Spatial editing, player input, terrain, rendering, physical representations of packets and assemblies |
| Entity compositor | Blueprint graph, component registry, attachment frames, structural validation, compilation and topology changes |
| Python | Async coordination, jobs, packet routing, logical state, persistence, permissions and external adapters |
| Physics backend | Authoritative dynamic pose, velocities, collision contacts, forces and articulated constraints |
| SWI-Prolog | Symbolic descriptions, constraints, type checking, derivation, planning and proposed effects |
| Extensions | Neural controllers, NSR, audio, mathematical engines, files and other authorized services |

### Authority rules

- Luanti owns terrain placement, player interactions and ordinary game inventory.
- The entity registry owns approved blueprint revisions, component identities and connections.
- The physics backend owns the dynamic transforms of each externally simulated assembly; Luanti must not independently apply competing physics to it.
- Python owns managed computational packets, execution records, logical queues and the authorized effect pipeline.
- Prolog derives conclusions and proposes changes; it is not an unrestricted mechanism for mutating the actual world.
- Presentation entities are projections of persistent state, not authoritative records. Mapblock unloading must not delete an assembly or computational packet.

## 3. Entity model

An entity has a stable UUID, a designated root component, one or more core blocks and a graph of components and connections. The root defines a reference frame; it need not coincide with the centre of mass or the primary controller. An entity may contain subassemblies, other cores and multiple controllers.

Define an entity as `E = (B, J, P, C, S)`:

| Symbol | Meaning |
|---|---|
| B | Component blocks and rigid bodies |
| J | Mechanical joints and constraints |
| P | Mechanical anchors and communication/resource ports |
| C | Controllers and control bindings |
| S | Dynamic physical and computational state |

Mechanical connections form a graph, not merely a tree. Closed loops, multiple fasteners between components, multi-core assemblies and cross-bracing must be representable even if an initial physics adapter supports only a subset. Unsupported topologies should be rejected with clear diagnostics rather than silently approximated.

### 3.1 Component definitions

Each component definition includes a stable type identifier and version, parameter schema, visual geometry, collision geometry, material properties, local attachment frames, resource ports, sensors and optional control interfaces. Each instance has an independent UUID, local pose, parameter values and current state.

Attachment frames can be placed freely on faces, edges, corners or internal geometry; they are not limited to a fixed number of voxel faces. Use a documented coordinate convention, metres for lengths, kilograms for masses, seconds for time, radians for angles and normalized quaternions for rotations in the interchange format. The Luanti adapter must explicitly convert between engine and physics coordinate conventions. Mirroring must reflect both geometry and attachment frames correctly, not merely negate a position coordinate.

### 3.2 Fasteners and actuators

Connections are first-class, inspectable objects with UUIDs, endpoint anchors, type, parameter values, state and optional sensor/control ports.

| Connection | Physical interpretation | Representative parameters |
|---|---|---|
| Fixed | Bolt, weld, bracket | Stiffness, break force, break torque |
| Revolute | Hinge, bearing, rotary motor | Axis, angle limits, friction, torque |
| Prismatic | Linear rail, hydraulic/pneumatic piston | Stroke, velocity, force, damping |
| Spherical | Ball-and-socket | Angular limits, friction, stiffness |
| Spring/damper | Suspension, ligament | Rest length, stiffness, damping |
| Cable/tendon | Tension-only link, winch, muscle | Rest length, tension limit, contraction |
| Coupler | Docking, latch, magnetic connector | Compatibility, capture tolerance, release policy |
| Transmission | Gear, shaft, clutch, differential | Ratio, backlash, torque limit, engagement |

Hydraulic and pneumatic actuators should first expose bounded force/position/velocity control; pressure, pumps, reservoirs, valves and fluid networks can be implemented in a later fidelity tier. Fatigue, flexible materials and fracture similarly require explicit simulation models and validation; merely adding a parameter does not simulate the phenomenon.

### 3.3 Multiplexed networks

Components can participate in independent mechanical, electrical, hydraulic, pneumatic, computational, neural, material and thermal networks. Mechanical connectivity does not imply electrical or computational connectivity. Each network has its own typed ports, compatibility and transfer semantics. A single coupler may provide multiple compatible channels.

### 3.4 Illustrative blueprint

The following is a proposed interchange shape, not a finalized schema or executable program. IDs are abbreviated for readability.

```json
{
  "schema": "slf.entity.v1",
  "entity_id": "rover-01",
  "revision": 1,
  "root_component": "core-01",
  "core_components": ["core-01"],
  "components": [
    {
      "id": "core-01",
      "type": "structure.core",
      "position_m": [0, 0, 0],
      "orientation_xyzw": [0, 0, 0, 1],
      "parameters": {"dimensions_m": [0.8, 0.3, 0.5]}
    },
    {
      "id": "wheel-01",
      "type": "mechanics.wheel",
      "position_m": [0.45, 0, 0],
      "orientation_xyzw": [0, 0, 0, 1],
      "parameters": {"radius_m": 0.2, "width_m": 0.1}
    }
  ],
  "connections": [
    {
      "id": "joint-01",
      "type": "revolute",
      "a": {"component": "core-01", "anchor": "right_axle"},
      "b": {"component": "wheel-01", "anchor": "hub"},
      "parameters": {"max_torque_nm": 10},
      "actuator": {"type": "rotary_motor", "mode": "torque"}
    }
  ],
  "controllers": [],
  "networks": []
}
```

Anchor definitions, dimensions, mass, local transforms and control interfaces are resolved from versioned component definitions. Validation must ensure both endpoint frames agree in the initial configuration, unless the selected joint explicitly allows an offset.

## 4. Compositor user experience

The construction editor is a first-class interface, with these required tools:

| Tool | Function |
|---|---|
| Select / inspect | Identify components, joints, properties and ports |
| Translate / rotate / scale | Grid-snapped or continuous placement |
| Anchor editor | Place and orient attachment frames |
| Fastener tool | Connect arbitrary compatible anchors |
| Mirror / array | Symmetry and repeated structures |
| Joint editor | Degrees of freedom, limits, motor modes and constraints |
| Material editor | Mass/density, friction, elasticity and appearance |
| Group / explode | Reusable subassemblies and internal inspection |
| Wiring / piping | Connect resource and computational networks |
| Test bench | Exercise joints and inspect sensors before deployment |
| Blueprint library | Save, import, export, duplicate and version entities |
| Undo / redo | Transactional construction editing |

Modes: physical render, mechanical skeleton, anchor frames, exploded assembly, collision geometry, mass/centre of mass, stress/force diagnostics, computational flow, neural activity and hypothetical blueprint overlays.

Procedural components include rods, beams, panels, wheels, gears, springs, cylinders, shafts, propellers, chassis and skeletal segments. A parameter change regenerates or updates visual geometry, collision geometry, anchors and physical properties consistently. Prototype with simple primitives and reusable mesh assets before relying on arbitrary runtime mesh generation; standard Luanti asset and rendering capabilities need an explicit feasibility spike.

## 5. Entity compiler and runtime lifecycle

```mermaid
flowchart TD
    B[Versioned blueprint] --> V[Schema and structural validation]
    V --> C[Entity compiler]
    C --> R[Visual representation]
    C --> P[Physics bodies and constraints]
    C --> I[Sensor and actuator interfaces]
    C --> S[Symbolic facts and contracts]
    P --> T[Instrumented test bench]
    T --> D[Deploy or revise]
```

Compiler responsibilities:

1. Resolve versioned component types, parameters, materials and anchors.
2. Validate finite values, dimensions, transforms, connectivity, joint compatibility and initial constraint closure.
3. Compute masses, centre of mass and inertia; combine rigid clusters where safe.
4. Generate collision shapes and articulated constraints, preserving individual component identities.
5. Generate rendering descriptors, controller I/O manifests and symbolic facts.
6. Produce a deterministic compilation artifact with diagnostics and a blueprint hash.

Rigid cluster optimization must not erase breakable joints or independently detachable parts. Preserve the original graph and rebuild the affected cluster on a topology change when necessary.

Lifecycle: draft -> validate -> compile -> test -> deploy -> active -> modify or detach -> persist/recover. Live edits use an explicit transaction and expected revision. Reject stale or incompatible edits without damaging the current assembly. Save blueprints separately from runtime snapshots so users can create fresh instances or resume existing ones.

### Dynamic assembly

Two entities can dock without losing their original UUIDs or cores. A composite can have its own identity and expose aggregate ports. On detach or fracture, partition the affected mechanical graph, preserve component state and velocities as appropriate, create or recover independent assembly records and reconcile resource networks. If a disconnected fragment lacks a core, represent it as a physical fragment until assigned a core; do not invent a controller or discard it. Dynamic coupling is a validated, atomic topology operation and requires compatible anchors, permissions and solver support.

## 6. Physics backend

Luanti is the spatial frontend; its entity attachment mechanism is not a substitute for a general articulated rigid-body solver. Introduce an independent physics adapter. PyBullet is the proposed first candidate, not a final commitment. Benchmark support for compound bodies, joint limits, closed-loop constraints, docking and terrain contacts before locking the choice.

| Subsystem | Initial target, subject to measurement |
|---|---|
| Physics fixed timestep | 120–240 Hz |
| Motor control | 60–120 Hz |
| Luanti synchronization | 10–20 Hz |
| Neural control | Configurable, with explicit timebase |
| Symbolic reasoning | Event-driven |

Maintain a fixed-step simulation clock independent of wall clock. Use interpolation in the visual layer where supported. Avoid forcing Luanti to wait for physics, Prolog or external controllers. Define terrain collision export, revisions, active-region boundaries and a policy for missing terrain before deploying free-moving assemblies. A first demonstration may use a bounded flat test arena to reduce terrain synchronization complexity.

Sensors expose timestamped pose, velocity, acceleration, joint angle, effort, contact, strain, pressure, energy and damage measurements where supported by the selected model. Unsupported measurements must be marked unavailable, not fabricated. Actuators support bounded commands with defined units, command expiry, safe fallback and ownership arbitration.

## 7. Spatial computing as a component library

Computational machines must be insertable into physical entities as well as static factories. The abstract logical world is `W(t) = (V, E, Q, M, K, A)` for nodes, connections, queues, local memory, knowledge and available actions. A machine maps typed input, state and knowledge to output, updated state and effect requests. Physical adjacency and logical connectivity are distinct.

Initial library: generator, FIFO conveyor, unconditional router, filter, splitter, merger, register, accumulator, delay, synchronizer, evaluator, unifier, constraint solver, observer, assembler and compiler. Later add neural microcircuits, encoding converters, external I/O and graph-rewriting machines.

Data types: primitive values, lists/maps/matrices, complex/quaternion/octonion values, symbolic terms and clauses, graphs, signals, neural spikes, hypotheses, observations, proofs, coordinates and external object references. Large payloads belong in a content-addressed or otherwise durable object store; visible tokens carry references.

```json
{
  "schema": "slf.packet.v1",
  "packet_id": "packet-42",
  "type": "integer",
  "value": 42,
  "tags": ["experiment"],
  "logical_tick": 1204,
  "created_by": "generator-01",
  "lineage": {"parents": [], "operation": "generate"}
}
```

Packets have unique identity and provenance. Explicit copying creates new identities with parent links. Queue transfers preserve identity. Execution reserves inputs, evaluates against a frozen code/state revision, validates outputs and commits changes transactionally. Full queues apply backpressure. Duplicate responses must not duplicate outputs; worker failure must not silently consume inputs.

## 8. Communication, persistence and security

Initial transport: asynchronous batched HTTP between Luanti and Python, with external WebSockets available to subscribers. Keep Luanti security enabled and grant only the required mod HTTP access. Use a local authenticated session bound to loopback by default. Do not require unrestricted LuaSocket or disabled mod security for the first version. Raw TCP or other transports can be added behind the protocol interface after profiling.

Initial Python stack: FastAPI, asyncio, in-memory dictionaries and SQLite. Use persistent SWI-Prolog workers via the Machine Query Interface (`swiplserver`); evaluate Janus as an optional backend after benchmarks. Long-running work must not block the asyncio event loop. Separate persistent storage, in-memory caches and the visual projection.

| Proposed API | Role |
|---|---|
| GET /v1/health | Dependency and runtime health |
| GET /v1/capabilities | Plugin and supported feature discovery |
| POST /v1/session | Establish authenticated world session |
| POST /v1/sync | Revisioned event batches and acknowledgement |
| POST /v1/entities/validate | Validate blueprint |
| POST /v1/entities/compile | Compile blueprint |
| POST /v1/entities/deploy | Instantiate compiled entity |
| POST /v1/entities/modify | Transactional topology or property edit |
| POST /v1/control | Submit bounded actuator commands |
| POST /v1/execute | Submit computational job |
| POST /v1/cancel | Cancel job |
| GET /v1/inspect/{id} | Inspect state and provenance |
| GET /v1/graph | Query topology |
| GET /v1/metrics | Instrumentation |
| WS /v1/events | External live subscribers |

Every mutating command carries a request ID, session identity and expected revision. Keep acknowledgement cursors, deduplication records and recovery snapshots. External effects go through capability-specific authorization and an effect journal. Exactly-once execution of arbitrary external effects cannot be guaranteed without cooperation from the external system; use idempotency keys or explicit uncertain-outcome reconciliation.

Use caches only for pure computations, keyed by code, inputs, relevant state/knowledge revision, engine version and declared dependencies. Do not replay side effects from cached answers. Prolog modules are namespaces, not security boundaries. Treat executable books as untrusted: restrict their vocabulary, validate terms, enforce resource limits and isolate worker processes as appropriate. No arbitrary shell execution or file access from untrusted code books. Validate all external controller and plugin inputs.

## 9. Symbolic representation and code books

```prolog
entity(rover_01).
core(rover_01, chassis).
component(rover_01, left_motor).
component(rover_01, left_wheel).
fastener(joint_01, chassis, left_motor, fixed).
fastener(joint_02, left_motor, left_wheel, revolute).
actuator(joint_02, torque_motor).
control_port(joint_02, torque_command).
sensor_port(joint_02, angular_velocity).
```

These predicates are proposed SLF vocabulary, not SWI-Prolog built-ins. Symbolic facts should be derived from a particular blueprint or runtime snapshot, with identity, revision and provenance. Do not mistake an asserted candidate for a verified observation.

Code books are versioned computational objects with UUID, content hash, author, dependencies, declared inputs/outputs, determinism, execution mode and validation state. Book types: scripts, predicates, definitions, grammars, contracts, blueprints, experiments, hypotheses, proofs, capability declarations and possible-world assumptions.

Pure book example:

```prolog
classify(N, negative) :- N < 0.
classify(0, zero).
classify(N, positive) :- N > 0.
```

The runtime binds input values through a validated interface, runs the permitted predicate and commits typed outputs. Effects such as notifications are declarative requests handled separately by authorized Python adapters.

## 10. Composites, alternative worlds and NSR integration

A selected spatial subgraph can become a reusable composite with extracted typed interfaces, contracts, dependencies, internal layout and serialized structure. A composite can be represented by one block while preserving its editable underlying blueprint. Compilation and expansion should preserve observable behaviour within declared tolerances, not necessarily identical placement.

Maintain alternative world configurations separately from the actual world. A Kripke-inspired model uses worlds, a labeled accessibility relation and a valuation. Accessibility represents permitted candidate transformations, not proof of physical feasibility or experimental success. Hypothetical blueprints should be inspectable and testable before approval and deployment.

```prolog
accessible(actual, candidate_a, add_motor(left_leg)).
accessible(actual, candidate_b, rewrite_connection(joint_02)).
accessible(actual, candidate_c, introduce_controller(neural_01)).
```

NSR and spiking neural systems integrate via adapters, not by requiring the repositories to merge. Controllers discover typed sensors and actuators, receive timestamped data and issue bounded commands. They may request structural changes through the compositor, subject to capability checks, validation and explicit review policy. A dynamic collective can share mechanical, resource and computational ports while retaining independent cores. This provides an experimental substrate for embodied cognition and temporary functional collectives.

## 11. Extension system

A plugin manifest declares version, component types, packet types, sensors, actuators, visual descriptors, symbolic vocabulary, dependencies and requested capabilities. Plugins should advertise functionality at runtime. Installing trusted executable code is distinct from authoring a restricted code book. External integrations include mathematical tools, NSR, SNNs, audio analysis, procedural geometry, robotics, files and permitted scientific apparatus.

## 12. Proposed repository layout

```text
SpatialLogicFabric/
  luanti/spatial_fabric/
    init.lua
    mod.conf
    compositor/
    components/
    rendering/
    transport/
    textures/
    models/
  runtime/
    protocol/
    entities/
    compiler/
    physics/
    controllers/
    scheduler/
    persistence/
    capabilities/
  symbolic/
    entity_model.pl
    machine_contracts.pl
    type_system.pl
    evaluator.pl
    possible_worlds.pl
  plugins/
  schemas/
  examples/
  worlds/
  tests/
  benchmarks/
  documentation/
  launcher.py
  setup_windows.ps1
  start.bat
  README.md
```

The core runtime and compiler should run headlessly for tests. The Windows launcher should discover dependencies, start and stop services, manage ports, retain logs, select examples and verify graceful shutdown. Database and subprocess lifecycles must be explicit.

## 13. Revised development roadmap

The entity-first priority supersedes the earlier factory-first ordering.

| Phase | Deliverables | Exit gate |
|---|---|---|
| 0 — Feasibility | Verify Luanti bridge, rendering/selection, physics adapter and Windows installation | A bounded visual object follows authoritative external physics without blocking Luanti |
| 1 — Entity foundation | UUIDs, component registry, anchors, blueprint schema, persistence and graph validation | Multi-component blueprint round-trips without identity or transform loss |
| 2 — Compositor | Place, rotate, fasten, mirror, inspect, save/load, undo/redo | User builds and reconstructs a rigid assembly from parts |
| 3 — Physics compiler | Rigid clusters, mass/inertia, collisions, hinges, motor and piston | Articulated test rig moves reproducibly within declared limits |
| 4 — Instrumentation and control | Joint/contact sensors, control ports, keyboard/script/socket adapters | Headless and Luanti demonstrations expose consistent measured state |
| 5 — Dynamic composition | Docking, detachment, fragment handling, nested assemblies | Two entities connect and separate without identity or state loss |
| 6 — Spatial computing | Packet/queue library, registers, routers, restricted Prolog evaluators | A physical entity contains an operational computational pipeline |
| 7 — Advanced mechanics | Springs, tendons, transmissions, hydraulic networks and solver benchmarks | Supported models pass reference and stability tests |
| 8 — Research extensions | NSR, SNNs, possible worlds, experiments and reviewed self-extension | Controller proposes a validated blueprint change and records the outcome |

### First release: SLF v0.1 — Entity Construction Foundation

Target an independently installable Windows package with a Luanti mod, Python service, versioned entity schemas, simple component library, construction and inspection UI, persistent blueprints, basic physics adapter, headless tests and a launcher. Provide an articulated test rig with a core, rigid fasteners, a hinge, motor, piston and a sensor. Include an example rover if the foundation supports it reliably. Do not prioritize arbitrary code books or distributed computation ahead of the compositor.

### Demonstration progression

1. **Articulated test bench:** core, rigid attachments, rotary joint, linear actuator, sensor readings, save/reload.
2. **Modular rover:** controllable wheel motors, chassis, steering and interchangeable sensors.
3. **Robotic constructor:** articulated gripper, pickup, alignment and authorized fastening.
4. **Hydraulic machine:** pressure/force model, pumps and valves at the supported fidelity.
5. **Hexapod:** symmetrical legs, motor feedback, scripted then neural control.
6. **Musculoskeletal organism:** tendons, springs and contractile actuators.
7. **Dynamic collective:** docking, shared resources, controller negotiation and separation.
8. **Mathematical factory:** computational packets, symbolic classification, graphs, observations and proof inspection, including a mobile computational assembly.

## 14. Acceptance tests and research integrity

| Area | Required test |
|---|---|
| Coordinates | Root/local/world transform round-trip; mirrored left/right limbs attach correctly |
| Identity | Duplicate, save/load, move and dock without UUID confusion |
| Graph | Detect invalid endpoints, unsupported loops and stale revisions |
| Geometry | Visual/collision/anchor consistency after parameter changes |
| Rigid body | Analytical mass, centre-of-mass and inertia checks |
| Joints | Limits, motor command expiry, fixed-step convergence and stable constraints |
| Terrain | Contact consistency and explicit active-region boundary behaviour |
| Docking | Preserve component identities, velocities and compatible networks |
| Failure | Detach/fracture produces valid surviving assemblies or fragments |
| Persistence | Blueprint and state recovery after controlled restart/crash |
| Queues | FIFO, conservation, backpressure and no duplicate commit |
| Security | Reject unauthorized effects, invalid scripts and stale controller commands |
| Replay | Reproduce deterministic logical runs; quantify physics tolerances rather than assume bitwise reproducibility |
| Performance | Measure solver time, render/update cost, latency, memory and synchronization backlog independently |

Scale experiments gradually: 10, 100, 1,000 and eventually 10,000 logical components where feasible. Benchmark visual entities, rigid bodies, articulated constraints and logical machines separately. Record seeds, version hashes, timebases, physics settings, input traces, observations and known limitations. Never promote a hypothesis to a verified fact without reproducible evidence.

## 15. Decisions and unresolved engineering risks

- **User requirement:** entity construction/composition is the foremost eventual capability; at least one core per entity; many attached blocks and mechanical connections.
- **Provisional architecture decisions:** Luanti frontend, Python async coordinator, SWI-Prolog persistent worker, HTTP first, SQLite persistence, PyBullet candidate, Windows-first deployment.
- **Open decisions:** exact Luanti version and available asset pipeline; native versus external physics integration; solver treatment of closed loops and breakable clusters; terrain synchronization; network protocol throughput; component scaling; multiplayer ownership and permissions; fidelity of hydraulic, elastic and tendon models.
- **Current status:** design documentation only. No implementation, repository changes, runtime tests or physics benchmarks are claimed.

### Reference documentation for implementation verification

- Luanti Lua API: https://api.luanti.org/
- SWI-Prolog Machine Query Interface: https://www.swi-prolog.org/pldoc/man?section=mqi
- SWI-Prolog Janus: https://www.swi-prolog.org/pldoc/man?section=janus
- SWI-Prolog sandbox library: https://www.swi-prolog.org/pldoc/man?section=sandbox
- Bullet physics project: https://github.com/bulletphysics/bullet3

These are starting references for the implementation feasibility phase, not evidence that SLF has been implemented.

---

**Guiding principle:** Anything constructed spatially should be describable symbolically, compilable computationally, inspectable experimentally and reconstructable automatically. The entity compositor is the shared foundation that makes this possible.
