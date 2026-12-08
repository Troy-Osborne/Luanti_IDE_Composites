# Environment-first architecture (current direction)

## Intent
Luanti is the engine in which we build our own game/work environment. It is neither limited to existing game conventions nor merely a thin client for Python. Players should be able to create and manipulate useful systems in the world without starting external services. More complex computation can live in Lua, another mod, an external process or across several of these. These are interchangeable only when their actual contracts and timing/authority requirements match.

The existing spatial computing and entity compositor design remains available intact in the archive. All examples are invitations to extend the environment, not requirements to represent everything using a fixed set of machine types.

## Design around feedback
An interaction may observe state, compute or decide, request an action, observe its outcome and adapt. Several loops can be nested, connected or concurrent. Some are event-driven, some periodic, some user-driven. Continuous signals, discrete data, structured objects, binary references, errors, commands and external state changes must be representable. A system can publish inputs and outputs without requiring the user to construct a conveyor or entity.

A proposed endpoint contract includes a stable identity, declared input/output schemas or opaque type identifiers, supported commands and events, observable state, revision, timing expectations, error semantics and permissions. Adapters translate transport representations; they do not silently change the meaning of the loop. Avoid promising real-time equivalence across a network. Use explicit clocks, sequence numbers, bounded queues, stale-value policies and backpressure where appropriate.

Examples:
- A local Lua machine performs a computation and changes an in-game display.
- A sensor node sends observations to an external controller which returns a motor command.
- A simulation publishes state to an in-game instrument while the user changes simulation parameters.
- A local controller switches to an external implementation without replacing the spatial controls, assuming equivalent contract and timing.
- An external process sends an event to update a world object even when no formspec is open.
- A project exists wholly within the game and can later expose selected interfaces to external software.

## Interaction and presentation
A world object may expose an interaction provider. Right-click is a convenient default, not the exclusive interaction mechanism. Context may include object identity, player permissions, view mode and current state. Providers can offer a native formspec, reusable widgets, a declarative interface description, or direct world interaction. External descriptors must be validated and rendered by trusted local code; do not accept arbitrary executable Lua or unrestricted formspec markup from an external process.

Design toward dynamic fields, actions, inspectors, tables, charts, live visualizations, contextual help, graph editors, drag/placement tools and revision-aware updates. Keep rendering separate from behaviour. A user interface is a projection of the underlying state, not the state authority itself. A closing form must not terminate a running feedback loop.

## Extensibility
Start with small composable services: object identity, local registry, optional transport adapters, interaction registration, state, scheduling and events. Avoid a mandatory central broker, fixed list of domains or mandatory entity graph. Let plugins add data types, codecs, object classes, renderers, capabilities, event sources and sinks, controls and other interaction conventions. Use versioned contracts, capability discovery and explicit extension ownership. Prefer ordinary mod APIs over a custom language when sufficient.

Develop an optional custom Luanti game distribution with a default toolbox and environment-building tools, while keeping shared APIs usable by other games. The mod is the first slice, not the full game.

## Runtime and authority
The game owns game-world changes and validates external requests before applying them. An external simulator can own its own state, and an optional physics solver may own designated assembly poses. Choose authority per resource, never per whole architecture. The transport should be replaceable: loopback HTTP is the initial adapter, not a requirement for local operations or a permanent limit.

Local trusted mod code may register capabilities. User-authored code and external effects require separate authorization. Remote event subscriptions, high-rate signals and public multiplayer require more robust security and scheduling than the current prototype. Do not expose unbounded synchronous local handlers to the main game loop.

## Prove the abstraction
1. Start Luanti alone and use a local capability, via both a command and an object interaction.
2. Start the optional bridge and invoke a remote capability through the same workbench.
3. Implement one stateful feedback loop with two interchangeable processing providers; compare outputs and timing under deterministic stimuli.
4. Receive a host-initiated event while the UI is closed; update the relevant object.
5. Register an entirely new project-specific widget and data type without changing the core.
6. Disconnect and reconnect an external provider; observe bounded degradation while unrelated local loops continue.

The first two are M0 smoke-test goals; the rest are future acceptance tests, not implemented features.

## Spatial IDE construction as a central objective
The game must enable construction of application-specific 3D IDEs for external software and native systems, with the world acting as interface, memory, abstract machine and physical environment. These roles overlap and are extensible; external integration is central even though local use is independent of external processes. [Spatial IDE contract](SPATIAL_IDE_CONTRACT.md) defines the long-term integration requirements and embodied cognition direction without changing the current test gate.
