# Spatial operating environment — mission and architecture
The user inhabits the operating environment. Luanti is the engine, not the OS kernel of the host computer: the project is a spatial operating shell and application construction/runtime environment, with native and external providers. The user should not have to leave the world for ordinary application interaction. Host permissions, initial installation and recovery may still need conventional tools. Do not reduce this to a technology/automation game, a graph editor, or a PrismPulse frontend.

## Operating abstractions
- Application registry: discovery, availability, declared interfaces, capability grants, identity and lifecycle. Providers can be entirely local, host-backed, or hybrid.
- Spatial desktop: persistent rooms/workspaces and user-defined stations, right-click inspectors, generated controls, instruments and in-world direct manipulation. Interfaces are constructible data, not hardcoded per program.
- Memory/files: stable resource IDs, revisions, references, ownership, explicit read/write scopes, safe snapshots and provenance. Actual host storage remains under host authority.
- Process/task environment: controlled start/stop/monitor operations where declared, job states, cancellation, bounded scheduling, failure isolation and diagnostic export. Do not equate a graph tick with an OS process.
- Abstract machine: pluggable computation and data contracts, temporal semantics, feedback independent of interface lifetime, native/external provider substitution. Preserve the packet, code-book, symbolic and composite directions from the archive.
- Physical environment: entity constructor with stable cores and graph-based arbitrary anchors, fasteners, articulated components and independent resource networks; physical sensor/action loops for embodied research. Topology compiler is not physical simulation.
- Extension model: applications, data types, renderers, codecs, controls and mechanisms can extend the environment without a core rewrite. User-created workspace blueprints and trusted provider declarations share a binding vocabulary.
- Intuitive interaction: default guided first use, contextual help, recovery and off-path exploration, not compulsory tutorials. Keep automatic tests separate from human usability confirmation.

## PrismPulse review (user-supplied 2.0 Windows bundle)
Reviewed prism/ipc.py, prism/ipc_client.py, docs/IPC_GUIDE.md, tests/test_ipc_refinement.py, prism/graph.py, prism/storage.py, prism/recovery.py and prism/ux.py. Its IPC Bridge is a self-contained loopback TCP JSON-lines service with session token, 8 connection slots, line and channel limits, normalized inputs, expiry, smoothing, telemetry and teardown. The client needs only stdlib. The actual control protocol is specific to PrismPulse, not a universal application contract. Its rendered image telemetry includes scalar features and optional low-resolution grids. Graph error isolation, guided workflows, project persistence/recovery and diagnostic testing are useful patterns to study and adapt; GUI and image-processing code should not become Luanti dependencies. No license file found in supplied ZIP: do not vendor its implementation or assets until rights/provenance are confirmed. The adapter is independent code implementing the documented protocol. Do not publish the supplied ZIP or its test outputs.

## First application adapter (implemented, host-side)
Optional prism.hello, prism.telemetry and explicitly allowlisted prism.publish capabilities in the existing loopback HTTP bridge. Status distinguishes unavailable, provider rejection and uncertain publication (do not blindly retry). No arbitrary execution, external program launch, raw camera stream, remote sockets, or automatic effects. See PRISMPULSE_ADAPTER.md. The adapter works via the existing LAB-003 Host IDE when configured, not via an automatic generated spatial workspace yet.

## Next integrated development target
1. Application/resource registry and persistent project-specific spatial workspace definitions.
2. Trusted interface descriptors with readouts, typed actions, subscriptions, revisions and help. An adapter's manifest can supply descriptors; the user constructs bindings in-world. External applications do not supply raw executable formspecs.
3. Host-backed provider binding with bounded asynchronous scheduling, subscription/sequence handling, freshness and explicit errors. Use PrismPulse as one concrete acceptance target: a world-built control station changes a granted signal; a telemetry display observes actual reported rendering feedback; a local graph continues on disconnect. Preserve protocol-specific expiry and normalize only via explicit adapters.
4. Constructible physical components and arbitrary attachment frames; actuators/sensors expose the same integration concepts without imposing the animation engine's data model.
5. Native/external process lifecycle, project file and job controls, reusable workspaces, higher-order composites, symbolic/NSR and embodied experiments.

These are large integrated release goals, not claims of implementation. LAB-003 remains pinned for runtime tests; keep its game files unchanged while preparing the next release.

## LAB-004 through LAB-006 candidate
Persistent project desktop, placeable app stations, native resource books, generic native/host bindings with explicit read-only polling, and a per-project/station assembly draft editor are now implemented as cumulative candidate modules. Keep all earlier goals: general app manifests/typed controls, resource bindings, durable jobs, packet provenance, compositional machines, real mechanics and symbolic/embodied research. See TEST_LAB_006.md for limitations and consolidated validation.
