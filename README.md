# Luanti IDE

An extensible game and spatial development environment built in Luanti.

**Mission:** Build a rich interactive 3D environment in which people create, inspect, program, operate and connect systems. Most ordinary interaction, game logic, world state and feedback should live in the game itself. External programs are optional participants, not a mandatory backend.

The repository name is historical. Terminals, code books, entities, mechanical construction, data routing, Prolog, NSR, instruments and external applications are examples of what the environment can support, not a closed feature taxonomy. The entity constructor/compositor remains a flagship eventual capability.

## Design principles

- Local-first: a game with no Python process must still have useful functionality.
- Feedback-loop semantics: a component's observable inputs, outputs, events, state and timing matter more than its execution location.
- Extensible interaction: right-click, direct manipulation, contextual formspecs, generated controls and alternative interaction modes are supported through reusable interfaces.
- Both directions: outside systems can observe or send information into the game, and in-game systems can observe or act on outside systems, subject to explicit permissions.
- Open-ended: support diverse data and project types, without requiring them to be machines, packets, entities or any single metaphor.
- Keep game security enabled; external execution and access are explicitly granted by the host.

See [design direction](docs/ENVIRONMENT.md), [roadmap](docs/ROADMAP.md), [bridge protocol](docs/BRIDGE_V1.md), [quickstart](docs/QUICKSTART.md) and [original architecture](docs/archive/SLF_Architecture_and_Entity_Compositor.md). Historical specifications are retained, but their project-wide priority and mandatory external-runtime assumptions are superseded.

## Status

Early prototype mod, with an in-game workbench, local capability registration and optional authenticated host bridge. The custom game, general event fabric, descriptor-driven dynamic forms, external event ingress and compositor are future development; this is not yet a finished game.
