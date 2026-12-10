# LAB-011 — Object transport between the world and other processes

## Model
A packet is a stable ID, named ingress route, named destination and JSON text payload (maximum 8 KiB). External code submits to a loopback broker; Luanti polls its explicitly enabled route, processes the payload through three selected operations and records a completion journal in mod storage before sending the result to the broker. The broker stores an immutable completion. A destination process reads and explicitly acknowledges the result. Neither loading a mapblock nor closing a formspec changes ownership of the packet. A placed station creates a transient parcel entity if nearby space is loaded and clear; it represents the latest processed packet, not a physical conveyor or authoritative storage. Right-click it to inspect the latest input/output. Multiple station configurations can be saved; one worker at a time per world. One logical world consumer per named route.

## Native preview
Use /router (or inventory Router). Default steps increment, double, identity convert {"kind":"integer","value":4} to {"kind":"integer","value":10}. Select any three of identity, increment, double, uppercase, machine_pose and node_at. Identity preserves original JSON bytes; integer stages expect kind=integer and bounded integer value, text stage expects kind=text and value string (ASCII uppercase). Machine pose expects {"machine":"m2"} with an actual nearby machine ID. Node observation expects {"x":0,"y":2,"z":0} with actual integer coordinates within eight nodes of the operator, loaded and not protected. Observations are read-only; output schemas differ, so use identity for the remaining stages. Errors return rejected outcome with JSON error; no arbitrary Lua, shell or remote movement. Preview does not submit.

## Host setup (Windows PowerShell)
Extract the game ZIP. Run in repository root, with Python 3.10+ installed. Generate a private token (32 alphanumeric characters). Set the same token on bridge and Luanti server. Do not paste a real token into a book, chat, packet or GitHub.

    $env:LUANTI_IDE_TOKEN = "<your private token>"
    python -m bridge.server --mailbox objects.sqlite

Keep this process open. In Luanti's user-data minetest.conf, while Luanti is closed:

    secure.http_mods = luanti_ide
    luanti_ide.port = 8765
    luanti_ide.token = <your private token>

Preserve any other entries in secure.http_mods (comma-separated). Keep engine security enabled. Use a local singleplayer world, open /router, save route laboratory and Start polling. Native gameplay does not need the bridge. Poll interval 2 seconds, one outstanding request, pauses on error/disconnect/logout. Resume explicitly after restart; the journal is retained. No arbitrary URLs or executable payloads. All clients with the bearer token are trusted equally; NOT a public multi-tenant service.

In a second PowerShell window set the same environment variable. From the repository root:

    python examples/mailbox_client.py submit laboratory client '{"kind":"integer","value":4}' --id demo-001
    python examples/mailbox_client.py receive client --wait 30
    python examples/mailbox_client.py ack client demo-001
    python examples/mailbox_client.py status demo-001

PowerShell argument quoting varies by version. If JSON is corrupted, use the Python API below from a script instead of shell quoting. Use a new ID for a new object; same ID with identical content returns existing state; differing content conflicts. Never acknowledge before safely recording the result.

## Integrating your own Python process

    import json
    from examples.mailbox_client import call
    packet = call("submit", {
        "id": "nsr-trial-001",
        "route": "laboratory",
        "destination": "nsr",
        "payload": json.dumps({"kind": "integer", "value": 4})
    })
    result = call("receive", {"destination": "nsr"})
    if result["available"]:
        value = json.loads(result["result"])
        # persist/use result with result["id"] as idempotency key
        call("ack", {"destination": "nsr", "id": result["id"]})

## Webservers and other hosts
The bridge accepts HTTP POST /v1/invoke (submit/complete/ack) and /v1/read (pull/receive/status), with Authorization: Bearer TOKEN and body {"capability":"mailbox.submit","args":{...}}. The response wraps result in {"ok":true,"result":...}. A web application can call the local broker from its own trusted backend; do not embed the token in browser JavaScript. To forward a result to an operator-selected HTTP endpoint, run:

    python examples/mailbox_client.py forward client https://YOUR-SERVER/path

Only HTTPS (or HTTP loopback), no redirects, no broker token forwarded. One result per invocation; 2xx triggers acknowledgement. The receiver must deduplicate using Idempotency-Key and store result before returning 2xx. If delivery times out, outcome is uncertain: inspect the receiver before retrying. The relay does not silently retry or automatically accept arbitrary URLs from submitted data. To connect a remote broker without publishing the port, run it on its host's loopback and use an authenticated SSH tunnel on the Luanti computer, e.g. ssh -L 8765:127.0.0.1:8765 USER@HOST. Choose a free local port and set luanti_ide.port accordingly. A service on that host can submit directly to its local broker. Do not expose the broker's port publicly. Webhook relay may run from the broker host or another trusted tunnel client.

## Reliability limits
SQLite retains up to 256 records, including acknowledged records, so deduplication survives restart. Full mailbox rejects new work rather than discarding pending objects. No automatic eviction, per-client ACL, multi-world reservation, general exactly-once effects or automatic web delivery. For a new campaign, stop all workers, verify no pending/unacknowledged objects, back up the SQLite database with SQLite's backup facility or shut the bridge down and copy database files, then start with a new filename. Mod-storage write/readback is not a guarantee against sudden power loss; replaying pure processing is safe, but differing completion after a crash or concurrent consumer is rejected. Review uncertain completion via status; pause and preserve journal rather than clearing it blindly. External delivery is at-least-once only if the operator retries with receiver-side idempotency. The bridge remains sequential; long-running external work belongs in separate worker processes.

## Vision
The named route is the first portable interface for a spatial factory of computation. Next: physically composable pipelines, typed multi-input packets, persistent route graphs, named grants, streaming sensors, multiple independent worlds, explicit worker leases and authorized NSR embodiment commands.
