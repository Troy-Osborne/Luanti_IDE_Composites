# Bridge v1 (M0 prototype)
Transport: HTTP POST JSON to 127.0.0.1:8765 by default, with Authorization: Bearer <token>. All endpoints require authentication. A token is configured on the host and in server-side Luanti settings; never place it in game items or commit it.

- POST /v1/capabilities with {} returns {"ok":true,"result":[{"name":...,"description":...,"input":...}]}.
- POST /v1/invoke with {"capability":"math.add","args":{"a":2,"b":3}} returns {"ok":true,"result":5}.
- Errors return {"ok":false,"error":"..."} with an appropriate HTTP status. Input is bounded to 64 KiB. Each Lua request has a callback; no retry for side effects.
- Capabilities are registered Python callables, not commands interpreted from user text. Only explicit local trusted code can register new adapters.
- Workspace access is off unless the host operator selects a root. Read-only paths are checked against the resolved root; this is not an adversarial OS sandbox. Do not point it at a sensitive directory or expose it to untrusted players.
- M0 uses a sequential standard-library HTTP server, not a job scheduler. Long-running capabilities must not be added until a bounded worker/job design is available.
- No persistent event subscriptions, cancellation, arbitrary code execution, physics, or write capabilities yet.

Future protocol: request IDs, typed inputs/outputs, durable job states, cursor-based event polling, per-capability grants, revision checks, cancellation and structured error codes. Lua uses asynchronous HTTP even though the initial host handles one request at a time.

The bridge is optional: local capabilities are registered and executed within Luanti. This document describes the HTTP adapter, not a mandatory runtime or the future universal feedback-loop protocol. See [environment architecture](ENVIRONMENT.md).

## LAB-005 extension
Capability catalog entries now declare mode read or effect; effect is the default for unclassified trusted registered functions. POST /v1/read uses the same request/response format as /v1/invoke but rejects capabilities not declared read-only with 403. The game binding monitor uses this route. The declaration must truthfully describe handler semantics; it is not a sandbox for arbitrary trusted code. All routes retain bearer authentication. No automatic effect retries.

## Embodiment mailbox

The opt-in LAB-010 mailbox carries observations, action replies, and reviewable body and controller proposals for deployed composites. It uses its own application credential alongside the existing game token. See the [setup and wire contract](EMBODIMENT.md#connect-an-external-application).
