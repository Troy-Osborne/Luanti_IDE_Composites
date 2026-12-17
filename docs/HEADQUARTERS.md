# Landship headquarters: a first cross-world worksite

A landship is not merely a vehicle. It is a visible place where bodies, assigned work, observations and results can meet. LAB-017 implements a deliberately modest first vertical slice: one HQ landship plus two local scout bodies, a dispatch console, automatic bounded reference control, and a result report. It is a central task board, not yet emergent swarm coordination or a rideable physical laboratory.

## Implemented fleet
| Role | Body | Purpose |
|---|---|---|
| HQ | 15-part landship | Contextual mission board and report view |
| Alpha | 9-part survey skiff | Independent short navigation task |
| Beta | 9-part survey skiff | Independent short navigation task |

The bodies remain ordinary persisted machine instances and can be operated via existing checked interfaces. Formation placement stages all three in a single validated copy of the machine database before commit. Entity rendering is a projection, not a distributed transaction. Unloaded, protected, obstructed or overlapping poses reject deployment. Missions are finite, session-local, and deliberately not restored as active on restart.

## Implemented local API
Trusted Lua `lab_machines.hq_snapshot(player_name)` returns a defensive report of a nearby HQ, with schema `slf.hq_report/1`, availability, HQ ID, round, active state, role/body mapping, and task records. A task records its ID, body, goal, expected revision, confirmed action count, status, last observation, controller label and optional termination reason. Report scope is local_kinematic_observation. No actuation rights are conferred. The read-only native capability `fleet.hq_status` exposes this report through the existing local registry with player context. This is not a new HTTP endpoint.

The task model checks proposed action against the latest observed body revision; confirmation compares the expected discrete pose and next revision with the actual observation. All applied actions go through the existing machine authority, sampled obstruction checks and persistence. There is no terrain perception beyond these checks. A blocked, stale or unconfirmed action terminates that task; an uncertain effect is not retried. Local task IDs are session-scoped. The queue is round-robin and capped at one movement per half-second, 24 per body, 45 seconds per dispatch. Human manual control takes precedence through revision checks; starting pilot cancels active assignments at the next scheduler tick.

## Future cross-project exchange (not wired)
The home worlds remain independent. Civilization of Minds can offer simulated contracts or hire specialised computational actors without leaving its RPG engine. NSR can investigate a controller in its own workbench and propose a bounded action or reusable recipe. Octonion Spaceflight can offer a different surveying environment. SWI-Prolog can verify prerequisites or reason about candidate task plans.

Proposed message families, compatible in spirit with the common IO direction:
- task.offer: stable scoped task reference, objective, inputs, evidence required, resource budget, deadline, owner.
- task.accept: actor identity from authenticated context, capability claim, budget reservation; does not grant control.
- body.observe: scoped body reference, observation tick/revision, units, validity and provenance.
- action.propose: task reference, observation revision, requested action, deadline; an authority-issued scoped lease is needed before applying.
- task.result: terminal status, confirmed observations, applied actions, cost and evidence references.
- artifact.propose: immutable candidate recipe or code artifact with source revision, evaluator and provenance; reviewed staging only.

Do not route a general action request through the shared-token scalar mailbox. Before an external controller moves a body, implement per-actor authentication, resource-scoped leases/fencing, receiver-owned deadlines, duplicate detection, arbitration, revocation and safe disconnect. Test refusal and reconciliation, not only success. Never let card text or a learned model confer its own authority. All economic rewards are simulated; no real financial implication.

## Development sequence
1. Validate the local HQ and add terrain/obstacle sensor ports, visible task waypoints, and a persistent report archive.
2. Add independent mind and task identities, explicit binding and a native task registry; compare local and remote adapters using the same observation contract.
3. Integrate NSR reference/controller proposals in an isolated fixture; compare latency, failure and transfer with the local baseline.
4. Enable a Civilization of Minds simulated contract to request work, accept it through an explicit grant and return evidence. The external engine source/import and host capability mapping remain prerequisites.
5. Compare central HQ dispatch with local negotiation, environmental markers and temporary recruitment; preserve equal budgets and held-out scenarios. Expand fleet size only after resource measurement.
6. Introduce detachable workshops, actual payload transport, assembly, repair and collective embodiments; require measured mechanical backend evidence before calling these physical operations.

The aim is a mobile headquarters for a distributed computational civilisation, not a central controller required by every organism.

## LAB-018 extension
[Fieldwork](FIELDWORK.md) adds a deterministic two-worker offer matcher and a bounded persistent terminal-report archive with five-cell terrain observations at confirmed destinations. Local read capability `fleet.hq_archive` complements live `fleet.hq_status`; no new remote grants. Active work remains session-local. See [current test guide](TEST_LAB_018.md).

## LAB-019 extension
The [HQ report bridge](HQ_REPORT_BRIDGE.md) adds an opt-in, local snapshot mirror with explicit publish and a distinct read-only client token. This connects the evidence interface at the host contract level; actual external partner clients and remote control remain future work.

## LAB-021 resident control

The [research lab](TEST_LAB_021.md) implements one supervised binding at a time. It uses checked motion and an optional trusted loopback proposal provider. Mission dispatch and pilot take priority. Remote actor authentication and autonomous fleet negotiation remain open. [Engine results](evidence/LAB-021.md).
