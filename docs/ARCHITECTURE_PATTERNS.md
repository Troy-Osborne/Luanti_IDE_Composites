# Spatial OS architecture patterns — working decisions, December 2026
Status: development contract; current implementation partial. Preserve the archived SLF design and the more recent spatial OS mission. The user inhabits the world; an application may use the world as memory, interface, abstract machine and physical environment simultaneously. These are roles, not exclusive application categories. The host OS remains underneath; not a kernel replacement.

## 1. Architecture shape
Use a local-first modular runtime with ports and adapters, not mandatory network microservices. Luanti hosts gameplay, native projects and the spatial shell. Python/Prolog/physics/PrismPulse are optional providers and can have distinct authority over particular resources. A game-only configuration must remain usable. Keep dependencies directional: domain models -> no engine/host dependency; services -> contracts; engine/UI/transport adapters -> service APIs. The current prototype has direct mod globals and separate storage; progressively narrow those to versioned interfaces, not a flag-day rewrite.
- Application registry and adapter: discover versioned capabilities and renderable contracts, bind to resources without app-specific GUI code. Preserve semantic distinctions between providers, including time, units, error and freshness. No schema inferred from examples.
- Command and revisioned aggregate: every mutation is an explicit validated request with actor, target, expected revision and operation ID. User UI, native machine and external controller enter the same authority boundary. Preview/destructive confirmation separate from execution.
- Repository and unit of work: resource owners validate and persist state atomically where the backend supports it. Multiple authorities require explicit reconciliation, not pretend distributed transactions. Existing world-node and mod-storage changes aren't atomic across crash; record intent/reconcile, preserve mismatches, do not overwrite.
- Model/view projection: stable IDs independent of coordinates or loaded mapblocks. Physical objects, formspecs, maps and logical diagrams are projections; unload does not delete logical state. Conversely a stale visual must not silently mutate another resource.
- Observer/event stream: bounded typed events, sequence and correlation IDs, cursor and freshness. A closed interface must not stop a process. A callback must not reopen an unrelated screen. Polling is an initial adapter, not the event architecture itself.
- Composite and compiler: compile a bounded spatial graph or mechanical blueprint to an execution/visual/physical/symbolic artifact. Preserve declared observational behaviour, interfaces and original editable definition. Logical and mechanical graph topology are independent.
- Strategy: substitute execution or solver implementations only under compatible observable contracts; do not equate synchronous signal ticks, packets, asynchronous jobs or physics steps.
- Memento: explicit snapshots and revisioned undo; undo of a local draft is not reversal of external effects. Reproducible experiment state is separate from edit history.
- Interpreter: code books are inert resources until a restricted validated language/evaluator is available. No arbitrary host shell or Lua evaluation via descriptors. Pure evaluation emits data; effects go through capabilities.
- Failure boundary: bounded queues, deadlines and isolated operation failures; distinguish denied, rejected, unavailable, stale, pending, uncertain. No automatic replay of uncertain side effects. Recovery must preserve user work.

## 2. Resource and operation contract (target, not existing universal API)
A resource reference has namespace, stable ID, type/version and authority. A resource view carries revision, availability, timestamp/timebase and value or reference. A command carries request ID, actor/grant, target resource, expected revision, operation, typed args, deadline and correlation ID. Result includes status, new revision when known, output references and diagnostics. Observations contain provenance, units, measurement time, receipt time and validity; stale values never silently become live observations. An external provider can advertise only explicitly granted capabilities; a UI field or schema does not grant permission. Provider registration is trusted code; received descriptor data is inert and validated. Do not log secrets or resource content by default.

## 3. Scope and lifecycle
World -> project -> workspace -> resource/station/process/entity, linked by references, not ownership implied by physical proximity. Projects can contain multiple independent graphs and assemblies; a station may expose several resources. Scope IDs may eventually be globally unique; current IDs are world-local. Migration must preserve old IDs. Native resource state, graph snapshots and station descriptors should be independently inspectable. Jobs: proposed -> accepted -> running -> completed/failed/cancelled/uncertain; cancellation is a request, not a promise rollback occurred. Processes own their clock and lifecycle; presentation owns view state. Pending external work must not survive reboot as an unverified active operation.

## 4. Design constraints
- Low-resource Windows-first: bounded active objects, conservative event rate, no mandatory heavy runtime, no busy-loop polling. Measure before raising limits.
- Local authorization with security enabled; host loopback by default, explicit grants; no tokens in books, world metadata or traces.
- Strict input budgets and schema versions; unknown capabilities unavailable rather than guessed.
- Reversible local operations when possible, explicit confirmation of destructive changes, no compulsory tutorial.
- Stable diagnostics per subsystem, automatic pure tests plus actual engine/transport tests; human confirmation only for usability and appearance.
- Don't use one general graph to erase distinct physical constraints, computational ports, ownership or evidence semantics.
- Preserve historical architecture and build pins; candidate code is not validated runtime evidence.

## 5. Implementation tracks and acceptance
A. Spatial shell: project registry, resource editing, application stations, eventually reversible move/rename/rebind and workspace sharing. Gate: same saved project opens after restart; station move preserves identity and references.
B. Application construction: explicit typed controls (LAB-007), then multiple controls, custom layout, resource binding, freshness and shared subscription scheduler. Gate: construct a PrismPulse or other app station without custom core code, observe actual control/telemetry feedback, disconnect safely.
C. Abstract machine: multiple graphs by project; typed packet identities and bounded FIFO/reservation/commit; composite interface extraction and deterministic expansion. Gate: same input/state and timing produce equivalent outputs, including failure and backpressure.
D. Physical constructor: persistent part IDs, anchor frames, mechanical network and separate control/resource networks; compiler emits solver-neutral definition. Implement bounded kinematics before benchmarked dynamics. Gate: reference motion, limits, contacts, repeatable sensor/action traces; no physics claims from visual preview.
E. Symbolic and experimental: restricted predicate/code books, explicit evidence/provenance, possible-world overlays and authorized controller proposals. Gate: replay a recorded experiment, compare local/external provider, distinguish observed vs inferred facts.
F. Process management: declared host task definitions, bounded jobs, stdout/result capture, explicit cancellation, read-only discovery and per-capability authorization. Gate: failed worker cannot block UI or consume inputs silently.
These tracks proceed concurrently in isolated modules, merge with independent diagnostics, and ship in cumulative builds. Current implementations are partial. Prefer vertical slices that demonstrate cross-role workflows over isolated demos.


## 6. Emergent Spatial Cognition extension (target)

The [new research direction](EMERGENT_SPATIAL_COGNITION.md) extends local-first modularity. Stable authority and validation govern mutable candidate data. Deliberate designs, evolution and swarms compete above the boundary. Preserve lineage and counterexamples; do not force all networks into trees.

Separate cognitive identity, body identity, execution placement, task ownership and control lease. Existing checkpoints remain body-specific evidence. Remote control requires scoped expiring authority, receiver-side deadline/revision validation, fencing, arbitration, revocation and safe fallback. Delegation conveys only explicit rights.

Begin with pure finite experiments and a real second IO consumer rather than speculative generalisation. Candidate code never silently changes the live runtime. See the [roadmap](ROADMAP.md) for acceptance gates.

## 7. Durable evidence boundary (LAB-020)
Separate simulation authority from receipt authority. Reuse typed snapshots and the loopback HTTP boundary with an optional SQLite receiver, configured source, bounded receipts and commit-before-acknowledgement. No control grant or proof of truth follows from a receipt. See [VPS evidence decision and gaps](VPS_EVIDENCE.md).
