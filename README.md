# Luanti IDE

An extensible game and spatial development environment built in Luanti.

**Mission:** Build a game in Luanti that enables people and applications to construct rich 3D IDEs for external software and native systems, integrating spatial interfaces, persistent memory, abstract machines and physical environments for later embodied cognition experiments. Most ordinary interaction and game logic should live in the game. External integration is a central goal, while external runtimes are optional for local work. See [spatial IDE integration contract](docs/SPATIAL_IDE_CONTRACT.md).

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

## Current gated playtest
Start with [S00-001 instructions](docs/TEST_S00.md) and the [test ladder](docs/TEST_LADDER.md). A minimal standalone game now lives in `games/luanti_ide_lab`. It runs without the optional earlier mod/host bridge. Runtime validation is pending; no subsequent layer is assumed working.

## Usability and Windows setup
See the [user experience contract](docs/UX_CONTRACT.md) and [setup tools guide](docs/SETUP_TOOLS.md). The installer, bundle-based updater, repair and read-only diagnosis wrappers are separate from the frozen S00 game. Their Windows runtime validation is pending.

## Current stage: S01-001
[S00 evidence](docs/evidence/S00-001.md): 8/8 passed on Luanti 5.17.0, normal shutdown. [S01 test instructions](docs/TEST_S01.md): persistent memory block, stable identity, revision, invalid-input recovery and verification across two sessions. S01 implementation awaiting runtime validation; no later layer implemented.

## S01-002: automatic-first testing
Boot the same S01 world, let tests run, confirm the actual formspec, exit and send the log. See [instructions](docs/TEST_S01.md), [automatic test policy](docs/AUTOMATIC_TESTING.md) and [prior evidence](docs/evidence/S01-001.md). The new suite is not yet runtime-validated.

## Independent development
See [preflight](docs/PREFLIGHT.md) for the developer-side log analyser and isolated S02 descriptor prototype. These do not modify or replace the current S01-002 test game. No extra action is required from the tester.

## S02 candidate branch only
See [S02 test plan](docs/TEST_S02.md). This branch adds a local provider registry and generated formspecs. Main remains the S01-002 playtest; do not treat candidate runtime results as established.

## LAB-003 — integrated candidate
[S01 runtime evidence](docs/evidence/S01-002.md) confirms foundation and persistence. [Integrated playtest](docs/TEST_LAB_003.md) combines generated interfaces, a persistent typed spatial dataflow workspace, optional local/host capability workbench and assembly topology prototype. No real articulated physics or external graph provider yet. Earlier build remains pinned; candidate runtime validation pending.

## Spatial operating environment
The game is an inhabitable spatial operating shell and application-construction environment, not merely a factory or dataflow editor. See [mission and architecture](docs/SPATIAL_OS.md). The optional [PrismPulse adapter](docs/PRISMPULSE_ADAPTER.md) adds host-side capability integration as a test of that general objective. LAB-003 game files are unchanged.

## LAB-006 cumulative development candidate
[One consolidated playtest](docs/TEST_LAB_006.md): [LAB-004 desktop](docs/BUILD_004.md), [LAB-005 generic bindings](docs/BUILD_005.md), [LAB-006 constructor](docs/BUILD_006.md). These extend LAB-003 without deleting existing graph or memory data. Runtime validation pending. The candidate adds spatial application stations, persistent project resource books, native/host capability binding and bounded read monitoring, editable assembly drafts and temporary analytic pose previews. The spatial OS is the goal; this is not a host kernel, arbitrary application launcher or physics solver.

## LAB-007 candidate
[Constructible application control panels](docs/BUILD_007.md) use explicit provider schemas rather than JSON examples as a source of typed controls. The earlier binding workbench remains available. See [architecture patterns](docs/ARCHITECTURE_PATTERNS.md) for intended ownership, resource, command, scheduling and projection contracts. Runtime validation pending.

## LAB-008 cumulative candidate
[One playtest](docs/TEST_LAB_008.md) combines LAB-006, [typed application panels](docs/BUILD_007.md) and [bounded packet execution](docs/BUILD_008.md). Development architecture is in [ARCHITECTURE_PATTERNS](docs/ARCHITECTURE_PATTERNS.md). Runtime validation pending; packet bench is session-local.

## LAB-009 — Machines and a starter game
[Player handbook](docs/PLAYER_HANDBOOK.md) · [Consolidated playtest](docs/TEST_LAB_009.md) · [Future vision](docs/VISION.md). The cumulative candidate adds a persistent machine workshop with rover, mech and crane templates, composition of named anchors, import from Entity constructor, in-world kinematic instances and controls, a starter inventory, five craftable construction nodes, four reusable items, nine recipes and a friendly survey companion. Open /guide or /machines. Native work requires no host. Full physics, broader world generation and engine validation are pending. Preserve existing worlds and all earlier spatial OS functionality.

## Vision for the future
An inhabitable, extensible spatial OS where you can design applications, construct and operate bodies, connect computation to sensors and actuators, and document and reproduce experiments inside the world. See [VISION.md](docs/VISION.md).

### LAB-009 diagnostics update
Open `/labstatus` or Session diagnostics from the desktop for current automatic results. No new dependencies or save format. See [playtest guide](docs/TEST_LAB_009.md). Our vision is an inhabited development environment where diagnostics, construction and experimentation are available inside the world.

## LAB-010 — pilot and embodied reference experiments
[Playtest and developer contract](docs/TEST_LAB_010.md). `/pilot`, `/navigate`, `/embody`: hold-to-enable motion and deterministic sensor/actuator trials. No new dependencies or world migration. Previous LAB-009 remains available. Runtime validation pending. Vision: constructible bodies with interchangeable control and observation contracts, inside a general spatial OS.

## LAB-011 object exchange
Use `/routes` for native typed transformations and opt-in durable external mailbox polling. See [object exchange setup](docs/OBJECT_EXCHANGE.md). This adds a first process-to-world-to-process data path; actual engine integration pending.

## LAB-012 — integrated routing playtest
[Install and test](docs/TEST_LAB_012.md) · [Object exchange](docs/OBJECT_EXCHANGE.md). Native /pipeline composes three typed operations with intermediate traces; external /routes retains its fixed transformation semantics. Added exact-ID mailbox inspection and an opt-in end-to-end probe. Nine standalone pipeline checks passed; actual Luanti and host roundtrip pending. Vision: an inhabitable computational environment, with physical and logical routing composed under shared contracts.

## LAB-013 — Guided discovery and cognition composites
New-player tutorial, /build guided body and attachment selection, /cognition inspectable sensor-memory-policy-actuator loop with bounded steering calibration. See [playtest guide](docs/TEST_LAB_013.md). Native-only reference composite, not live NSR. Existing advanced tools preserved. Vision: a world that teaches users to construct and investigate their own embodied computational organisms.

## LAB-014 — Research nursery
Typed four-role composite recipes, evidence-driven selection of a fixed or adaptive memory component, and /nursery with 64 reproducible reference trials. /cognition can recruit from actual kinematic turn evidence. [Playtest](docs/TEST_LAB_014.md) · [Standalone evidence](docs/evidence/LAB-014-preflight.md). Not yet an NSR neural controller. Vision: an extensible world in which embodied computational composites can be built, compared and refined from evidence.

## LAB-015 — Persistent minds
Explicit per-body cognitive checkpoints, validated restoration across sessions, separate working reset, and automatic archive diagnostics. [Morning playtest](docs/TEST_LAB_015.md). 12 standalone archive assertions passed; actual engine persistence awaits playtest. No autonomous movement or live NSR integration.
