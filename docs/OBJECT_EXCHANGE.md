# LAB-011 object exchange
Native demo: /routes, select increment, enter 41, Process local object. Result 42. Select route enable checkboxes. The same pure transformation runs on objects submitted from the host. Place an Object exchange station through /os. External polling is off by default, stops on error or player leave, and runs with forms closed. No Python is needed for local demo.

## Optional host
From repository root in PowerShell:
    $env:LUANTI_IDE_TOKEN = 'REPLACEWITHYOURPRIVATEALPHANUMERICTOKEN'
    python -m bridge.server --mailbox exchange.sqlite3 --destination demo
Configure the same private token and port in Luanti server settings (luanti_ide.token and luanti_ide.port), and include luanti_ide in secure.http_mods. Do not disable mod security. Use local singleplayer. Open /routes and Start mailbox. The server binds loopback only. All token holders are trusted with all registered operations; destinations are routing labels, not separate user accounts. Never expose this port publicly. For other hosts use a separately authenticated application gateway or SSH tunnel; no arbitrary outbound URLs are accepted.

POST http://127.0.0.1:8765/v1/invoke with Authorization: Bearer YOURTOKEN and Content-Type: application/json:
    {"capability":"objects.submit","args":{"id":"job-001","route":"increment","destination":"demo","kind":"integer","value":41}}
Then POST /v1/read:
    {"capability":"objects.collect","args":{"destination":"demo"}}
Repeat until available; value is 42 once Luanti completes the transformation. After your program durably accepts the result, POST /v1/invoke:
    {"capability":"objects.ack","args":{"destination":"demo","id":"job-001"}}
Use a unique ID per logical object. Reusing the same ID with identical content is idempotent; changed content conflicts. Acknowledged IDs remain as tombstones. Max 128 unacknowledged records and 4096 total records, so an operator must archive a full database offline before starting another. Results can be retrieved repeatedly before acknowledgement; consumer deduplication remains necessary. No arbitrary external side effects are retried. Processing is pure; a lost completion response may be safely reconciled by checking destination. Routes are fixed scalar transformations in this increment, not arbitrary Lua execution or physical conveyors. SQLite preserves mailbox data across process restart; route switches and polling authorization are session-local. No direct push to arbitrary web servers; your authorized consumer can forward results.

## Tests
python -m unittest discover -s tests -p test_mailbox.py
texlua tests/test_routes.lua
Actual Lua/HTTP integration requires Luanti and bridge. Existing game tests remain intact.

## Future vision
Typed structured objects, provenance and routing graphs, physical packet projections, named connectors and schema-driven forms, persistent topology, authenticated per-process grants, signed destination manifests, bounded webhook adapters, and NSR-controlled routing experiments. The world becomes a general computational intermediary, not just a terminal.

## LAB-012 inspection and probe
Read `objects.inspect` with `id` and `destination` to inspect a single submitted object without collecting unrelated jobs; it returns queued/ready/acked state and the result when available. Run `python -m bridge.exchange_probe --destination demo --ack` in a second terminal with the same token environment, after starting the bridge and /routes polling. Omit --ack to retain the result; resume a timed-out probe with its printed --id. Dedicated test destination recommended. /pipeline offers local three-stage composition only. No arbitrary URL or new authority.
