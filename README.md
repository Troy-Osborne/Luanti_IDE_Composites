# Luanti Spatial OS

**Build a world you can inhabit, program, experiment with, and teach to reorganise itself.**

An experimental game, spatial operating environment and research substrate built on Luanti. Construct tools, interfaces, machines and laboratories inside a shared three-dimensional world. Use the world as persistent memory, interface, abstract machine and physical environment.

We are building neither a replacement host kernel nor merely a vehicle simulator. Those machines are examples of what a general spatial operating environment can support.

## Emergent Spatial Cognition

**Architect the laws of the universe, not every creature that inhabits it.**

Elegant engineering is valuable, but it is not the only way to obtain useful behaviour. We want deliberate construction, mutation, recombination, local interaction, developmental growth and collective organisation to coexist and compete on evidence.

Our long-term goal is a habitat for computational entities with independent identities, interchangeable embodiments and cooperative capabilities. A mind might operate a rover, teleoperate a distant machine, delegate work to a swarm, or temporarily join a larger computational organisation. Knowledge transfer, remote control and migration of execution are distinct operations.

This is a research direction, not a claim of general intelligence, consciousness or implemented autonomous structural growth.

## Start playing

**Development candidate LAB-021 · Landship research lab**

[Run the demonstration](docs/TEST_LAB_021.md) · [Results and limitations](docs/evidence/LAB-021.md) · [Previous LAB-020 source](https://github.com/Troy-Osborne/Luanti_IDE_Composites/tree/d08b2c2a31493cdd9f64682d81cabe111b418e4e)

Use this checkout for LAB-021. The release links below track main.

[Download main ZIP](https://github.com/Troy-Osborne/Luanti_IDE_Composites/archive/refs/heads/main.zip) · [Playtest](docs/TEST_LAB_019.md) · [VPS setup](docs/VPS_EVIDENCE.md) · [Windows setup](docs/SETUP_TOOLS.md)

1. Install [Luanti](https://www.luanti.org/downloads/), extract the repository ZIP, and locate the user data directory from About.
2. Back up worlds and close Luanti. Run `Install_Lab.bat` for a fresh installation or `Update_Lab.bat` for an existing game. Review the exact target before confirming.
3. Create a singleplayer laboratory world. Follow the resumable first-run tutorial or skip it.
4. Construct a body, give it a simple adaptive controller and compare its behaviour with reference experiments.

Native play requires no Python, Prolog or remote server. The setup tools install the game, not the engine.

| Command | What you can do |
|---|---|
| `/tutorial` | Resume the guided introduction |
| `/hq` | Deploy a landship and two scouts, allocate survey offers and inspect reports |
| `/inhabit` | Bind a resident, transfer calibration or assemble a design at the HQ |
| `/hqarchive` | Inspect retained terminal reports and terrain samples; optionally publish a snapshot |
| `/hqpublish` | Explicitly publish HQ evidence to the configured local host |
| `/fleet` | Build and operate showcase composites without raw IDs |
| `/build` | Select a body and compatible attachment, save and deploy |
| `/cognition` | Calibrate a nearby body's steering, recruit a controller and save its mind checkpoint |
| `/nursery` | Compare deterministic cognition experiments |
| `/os` | Open the spatial desktop and applications |
| `/labstatus` | Read automatic test results |

Explore `/guide`, `/machines`, `/pilot`, `/navigate`, `/lab`, `/pipeline`, `/routes`, `/embody` and `/ide`. Right-click application stations and machine parts for contextual controls. For a demonstration, use /fleet to deploy a segmented landship or crane crawler, then compare normal and reversed steering in the cognition bench: set a target, probe twice, recruit from evidence, step and save. See the playtest instructions for the detailed sequence.

## Mobile headquarters — our first integrated worksite

Deploy a landship and two independent survey skiffs in a single formation. Dispatch both scouts from the landship's contextual mission board, watch their bounded local reference controllers navigate short assignments, and inspect their actual kinematic observations and results. Read the report through the native `fleet.hq_status` capability. Use `/hqstop` to cancel missions.

This is the first local demonstration of the vision: a landship becomes a headquarters for distributed computational work. Survey dispatch uses two conventional local baselines. The research lab has a separate opt-in NSR controller. The bodies and bounded terminal-report archive persist; active assignments are session-local. LAB-018 compares two possible worker assignments using estimated action cost, and samples up to five terrain cells on arrival. Read retained evidence through the native `fleet.hq_archive` capability. See [headquarters design and future interoperability](docs/HEADQUARTERS.md) and [fieldwork](docs/FIELDWORK.md).

### Resident control and assembly

Open **Research lab** on the landship. Bind a mind, turn twice to measure steering and try the same calibration on another body. Browse candidate designs or ask the optional NSR adapter to select a compact moving tool. Review the design, save it and deploy it through the existing workshop. The lab runs one bounded binding at a time. Use `/hqstop` to revoke it.

[The engine experiment](docs/evidence/LAB-021.md) compares the NSR reference and fitted Boolean circuits with native control. Transfer depends on compatible steering. The experiment covers kinematic motion and a finite set of assemblies. Neural control and autonomous growth remain research goals.

### Evidence can now leave the world

The optional Python bridge exposes a bounded, explicitly published HQ archive snapshot to other local processes. A distinct reader token grants access only to the latest report, not host operations or machine control. Native play remains independent of the bridge. This is the first evidence-exchange boundary for future NSR, Civilization of Minds and website integrations; those clients are not yet wired into the game.

[Set up and consume HQ reports](docs/HQ_REPORT_BRIDGE.md). LAB-021 verified publication from a disposable Luanti 5.10 world to the loopback mirror. Update the bridge as well as the game for whole-number JSON compatibility.

### Durable VPS evidence (LAB-020)

An optional dedicated Debian receiver retains bounded SQLite receipts across restarts even when Windows disconnects. The existing publisher uses an SSH local forward. Restricted clients read the latest explicitly published snapshot; no machine control. [Installation and acceptance tests](docs/VPS_EVIDENCE.md). No game code or world format changed. Four new host tests passed; real Windows/VPS acceptance remains pending.

## What exists today

| Area | Implemented candidate capabilities | Limits |
|---|---|---|
| Game | Starter inventory, crafting, tutorial and survey companion | Early laboratory sandbox |
| Spatial IDE | Projects, resource books, placeable stations, typed panels and bindings | Books are inert; no unrestricted code execution |
| Computation | Signal graphs, bounded packets and three-stage pipelines | Separate models and limited scopes |
| Machinery | Editable drafts, named anchors, rover/mech/crane and showcase fleet composition, persisted bodies | Kinematic trees, not general physics, walking or riding |
| Control | Local operation, pilot, assisted navigation, bounded HQ survey dispatch | Not a remote control service |
| Cognition | Four-role recipes, adaptive steering calibration, evidence-selected memory and per-body checkpoints | Separate from the optional NSR lab adapter |
| Inhabitation | Two world-local memories, checked action proposals and branch reuse | One active binding, local operator, optional NSR reference circuits |
| Research | Reference campaigns, intervention traces and diagnostics | Simulator results do not establish physical or neural learning |
| IO | Optional authenticated HTTP bridge, scalar mailbox and HQ snapshot mirror | Full-capability publisher token; optional restricted HQ reader; loopback only |

These are source capabilities, not a blanket assertion of runtime readiness. Earlier engine evidence and standalone tests are distinct from the recent unverified runtime integrations. The owner reported a successful earlier playtest with confusing construction; the exact tested build was not established. See [development history](docs/CHANGELOG.md).

## How we create

- **Deliberate:** build a valid assembly or controller with guided tools, symbolic constraints and reviewed recipes.
- **Evolutionary:** clone a candidate, mutate or recombine its structure, evaluate descendants and retain lineage.
- **Emergent:** let agents coordinate using local rules, environmental markers, recruitment and temporary coalitions.

The first has implemented foundations; the others are research tracks. A simple local rule may outperform an elaborate design, and a reliable designed controller may outperform evolution. Compare both under equal budgets and preserve useful complementary discoveries.

## Architecture direction

```mermaid
flowchart TB
  H[Human builders] --> S[Constructible substrate]
  E[Evolution and swarms] --> S
  N[NSR and symbolic researchers] --> IO[Versioned IO boundary]
  W[External tools and web services] --> IO
  IO --> S
  S --> K[Identity, authority, time, budgets, evidence]
  S --> B[Local and remote embodiments]
  S --> P[Spatial programs and experiments]
  B --> O[Observed outcomes]
  P --> O
  O --> R[Evidence and candidate library]
  R --> S
```

This is the target architecture. Retain the local-first modular game and optional providers. The trusted runtime validates resources and authority; mutable candidate structures compete above it. Keep mechanical, computational and social networks distinct. Never permit experiments to silently rewrite the trusted runtime, installed code or permissions.

See [architecture patterns](docs/ARCHITECTURE_PATTERNS.md), [spatial OS mission](docs/SPATIAL_OS.md) and [Emergent Spatial Cognition](docs/EMERGENT_SPATIAL_COGNITION.md).

## Connected research ecosystem

| Participant | Intended contribution |
|---|---|
| [NeuromorphicScheduleReasoner](https://github.com/Troy-Osborne/NeuromorphicScheduleReasoner) | Functional composites, learning, scheduling and controller proposals |
| [Civilization of Minds](https://github.com/Troy-Osborne/Civilization-Of-Minds) | Simulated contracts, technology exchange and specialist actors in its independent RPG world |
| SWI-Prolog HTTP services | Symbolic reasoning, constraints and evidence |
| Trogramming website | Dashboards, collaboration and authorised supervision |
| PrismPulse | Visual signals and feedback instruments |
| [VTuber Animation Engine](https://github.com/Troy-Osborne/VTuber-Animation-Engine) | Pose, expression and gesture interfaces |
| [Octonion Spaceflight](https://github.com/Troy-Osborne/Octonion_Spaceflight) | Alternative worlds and embodiments |

These are integration objectives, not a deployed connected ecosystem. Begin with the [bridge](docs/BRIDGE_V1.md), [object exchange](docs/OBJECT_EXCHANGE.md) and [PrismPulse adapter](docs/PRISMPULSE_ADAPTER.md). Share observable contracts only where semantics, timing, units and authority match.

The future NSR research loop exports pinned experiments, evaluates bounded candidates, returns evidence and artifacts, then independently reviews and stages approved changes. The live game is never an unattended code-write target.

## Roadmap

| Era | Focus |
|---|---|
| LAB-016–018 | Common IO, identity, reusable formspecs, manifests and showcase vehicles |
| LAB-019–022 | Independent minds and bodies, supervised telepresence and teleoperation |
| LAB-023–027 | Mutation, recombination, lineage and reproducible selection |
| LAB-028–032 | Swarms, environmental signals, docking and collective construction |
| LAB-033–037 | NSR controllers, remote reflexes, telecommuting and delegation |
| LAB-038–045 | External research, reviewed artifacts, staging and rollback |
| Beyond | Self-organising habitats and constructible computational societies |

Planning ranges, not delivery dates. Independent tracks may overlap; promotion requires evidence. [Detailed roadmap and acceptance gates](docs/ROADMAP.md).

## Developer orientation

- `games/luanti_ide_lab/` — custom game and native Lua mods.
- `bridge/` — optional Python host and mailbox adapters.
- `luanti/luanti_ide/` — earlier standalone integration mod.
- `tests/` — standalone and host tests.
- `tools/` — Windows setup and log analysis.
- `docs/` — player guides, architecture, experiments and evidence.

Keep mod security enabled. The existing shared-token bridge is trusted and loopback-only; destination labels are not separate accounts. Do not expose it publicly or store tokens in resource books. Remote deployments need a separate authenticated authority boundary.

Use the [automatic-first testing policy](docs/AUTOMATIC_TESTING.md), back up worlds, and share redacted debug logs after a normal exit and restart. Missing checks are not passes.

## Vision

Build a world where people and computational entities can invent machines, inhabit them, share their capabilities, construct larger organisations, and discover useful new ways of working together.

We do not want to prescribe every form of intelligence. We want to create the conditions under which new forms of computational organisation can emerge, be challenged, preserved and recombined.
