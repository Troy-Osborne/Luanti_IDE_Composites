# Emergent Spatial Cognition — project direction

This is ordinary project planning documentation reflecting the approved direction. New contracts are targets, not deployed APIs or a machine-validated architecture decision bundle.

## 1. Design constraints, not predetermined creatures

Retain the local-first modular runtime. Its trusted boundary enforces identity, authority, revisions, clocks, budgets, validation and evidence. Above it, permit diverse recipes, graphs, rules and organisation. Keep physical constraints, render frames, computational signals, resource flows, relationships and evidence distinct.

Prefer simple data and pure functions until a second implementation or real repeated invariant justifies an interface. Do not require a universal entity superclass, compulsory central coordinator or one graph type for all domains. Guided engineering is a valuable baseline, not the sole source of useful structures.

## 2. Creation pathways

| Path | Representation | Admission |
|---|---|---|
| Designed | Versioned assembly, recipe or rule | Validate intent and compatibility |
| Evolved | Immutable parent references, seed, typed mutation/recombination | Bounded disposable evaluation |
| Emergent | Agent rules, observations, local messages, environmental markers | Measure collective outcomes and resource use |

Clone configuration, not identity, credentials, live handles, control leases or unverified calibration. Mutate only explicitly mutable candidate data. Trust, permissions, budgets and evaluator criteria are outside the search space. No automatically executed generated code in the production host.

Preserve diverse useful specialisations, lineage, cost and limitations rather than only one winner. Reuse evolved parts in designed assemblies and designed parts as seeds for swarms.

## 3. Mind, body, execution and work

Target records:
| Record | Responsibility |
|---|---|
| Mind | Identity, cognitive recipe, learned knowledge, goals, lineage |
| Body | Geometry, physical resources, sensors, actuators, world authority |
| Binding | Mind/body relationship, compatible ports, calibration, mode, revision |
| Execution | Worker/substrate, clock, checkpoint and current process |
| Task | Objective, budget, owner, deadline, evidence and delegation limits |
| Lease | Authorised actor, actuator scope, expiry and fencing token |

The existing per-body checkpoint is a precursor to a binding. Preserve it as body-specific evidence. Different bodies can have different calibration. Multiple bindings do not imply concurrent permission; the resource authority arbitrates conflicts. Clone creates a new identity; migration transfers compatible execution and fences the prior execution. Moving control is not moving identity or consciousness.

Modes: local embodiment, read-only telepresence, lease-scoped teleoperation, remote task-based telecommuting, bounded delegation, collective embodiment with distinct actuator roles, and explicitly fenced execution migration.

## 4. Generalised IO

Target message families: discovery, observation, proposed action, authorised command, result, event, task and artifact proposal. Each envelope includes schema, unique message identity, correlation, scoped source/destination, typed payload and provenance. Authority comes from authenticated context, not untrusted fields.

Declare units, clock, validity, maximum payload, resource budget and effects per capability. Commands carry expected revision and authority-issued lease/fencing token; expiry is evaluated at the receiver. Observations carry freshness and validity. Record proposed, accepted, applied and observed separately.

Start with the existing mailbox for pure asynchronous objects. Local calls remain direct when appropriate; remote transport must not dictate domain semantics. A polling queue is not a realtime actuator channel. Use bounded queues, cancellation, backpressure, conflict detection, reconciliation and safe local fallback. Never expose unrestricted URL or code execution.

First acceptance: a Luanti body publishes a typed observation; a native and independent external client consume it. The external client proposes an action. Luanti validates revision, scope, deadline and obstruction before applying a checked movement. Repeat with duplicates, delay, disconnect, revocation and restart; no expired or unauthorised command may move a body.

## 5. Evidence and passive improvement

Candidate -> validate -> simulate -> evaluate -> retain/reject -> review -> stage -> promote.

Record source revision, recipe hash, lineage, seed, fixture, objective, budget, observed and applied actions, failures and evaluator version. Separate training from held-out evaluation. Test deliberate, random and adaptive alternatives under equal budgets. A successful trace is evidence for its conditions, not proof of general intelligence.

Investigate NSR functional and temporal composites: rendezvous, retention, suspension, release, recruitment and reuse. Symbolic checks can constrain uncertain proposals without requiring a symbolic explanation for every useful behaviour.

Export pinned snapshots and finite experiment requests to NSR. Candidate code runs only in disposable, isolated, resource-limited evaluation with no production credentials, world write access or unrestricted network. Independent evaluators and reviewed approval policies gate staging. Live code changes are explicit releases with compatible world backups and rollback. Declarative recipes may follow a narrower validated approval policy.

## 6. Useful showcase vehicles

| Body | Purpose | Composition experiment |
|---|---|---|
| Survey skiff | Observation and transport | Interchangeable sensor/cargo modules |
| Mobile crane crawler | Construction assistance | Reuse base, boom and stabilisers |
| Hexapod utility walker | Legged locomotion research | Limb recruitment; visual prototype first |
| Segmented landship | Mobile research and fabrication | Docked drive, workshop, routing segments |
| Bridge-layer | Cooperative infrastructure | Temporary structures, material constraints |
| Packet ferry | Data logistics | Spatial projections of authoritative objects |
| Mobile habitat | Collective body | Partitioned operators, remote scouts |

Begin with current anchors and kinematic bodies. Do not claim real forces, gait, passengers or docking until demonstrated. Each showcase needs a purpose and a measurable task, not just size.

## 7. Human experience

Teach by doing: build, deploy, inspect, sense, act, compare, preserve. Provide sensible next steps, reversible preview and compatibility choices without raw identifiers. Keep advanced editors available. Contextual forms are projections over the same resource authority. Show lineage, selected controller, remote/local status, stale observations, leases and evidence.

## 8. Architectural stop conditions

No extra service without demonstrated deployment or ownership need. No new common abstraction just because files resemble each other. No population expansion without measured budgets. No mutation of evaluation or permissions. No claim of emergence merely from procedural generation, learning without changed behaviour, or migration from a copied recipe.

See [roadmap](ROADMAP.md), [architecture patterns](ARCHITECTURE_PATTERNS.md) and [vision](VISION.md).
