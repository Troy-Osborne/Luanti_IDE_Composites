# Luanti IDE

A game-based, spatial integrated development environment for interacting with software, data, simulations, instruments and computational systems outside Luanti.

**Mission:** Make Luanti games a programmable, tangible interface to the outside system. The entity constructor/compositor is a flagship long-term capability, not the definition or limit of this project.

## What belongs here

- In-world terminals, code books, project browsers, run/debug/test controls, log displays, event monitors and interactive forms.
- External capability adapters for local applications, files, scripts, Python, SWI-Prolog, neural networks, NSR, audio, simulations and scientific instruments.
- Physical data carriers, queues, routers, registers, programmable machines and typed computational graphs.
- Entity constructor/compositor: central blocks, arbitrary attachment frames, fasteners, motors, hydraulics, articulated bodies, reusable blueprints and dynamic docking.
- Bidirectional state synchronization, authorization, inspectable provenance, experiment replay and external control.

Luanti is a frontend, not a requirement for backend computation. Ordinary non-spatial workflows must work without constructing an entity. Multiple Luanti games should be able to use the same bridge.

## Architecture

Luanti game/mod -> asynchronous authenticated loopback HTTP -> Python capability broker -> registered external adapters. Results return to the originating interface. Future external event subscriptions, Prolog reasoning and physics backends are independent extensions.

The host explicitly grants capabilities. Never expose arbitrary shell execution, arbitrary file paths or unrestricted code evaluation merely because a book or game object requests them. Keep Luanti security enabled.

## Status

M0 prototype: a local capability broker and in-game workbench. See [quickstart](docs/QUICKSTART.md), [bridge protocol](docs/BRIDGE_V1.md), [scope and roadmap](docs/ROADMAP.md) and [historical architecture](docs/archive/SLF_Architecture_and_Entity_Compositor.md). The earlier document is retained for its technical requirements; its entity-first project-level priority is superseded by this README.
