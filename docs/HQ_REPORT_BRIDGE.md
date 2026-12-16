# Headquarters evidence bridge — LAB-019

A local Luanti headquarters can explicitly publish its retained reports to the optional Python bridge. Other projects can consume the same versioned JSON without importing the game engine. This is a read-only evidence interface for external clients, not remote embodiment or automatic integration with NSR, Civilization of Minds, Prolog or a website.

## Set up on the computer running Luanti

From the extracted repository in PowerShell, generate two different strong ASCII alphanumeric secrets (for example, two independent GUIDs without hyphens).

```powershell
$env:LUANTI_IDE_TOKEN = [guid]::NewGuid().ToString("N")
$env:LUANTI_HQ_READER_TOKEN = [guid]::NewGuid().ToString("N")
python -m bridge.server --hq-reports
```

The publisher token must match the private `luanti_ide.token` setting in Luanti's minetest.conf. Use the existing bridge configuration in [BRIDGE_V1.md](BRIDGE_V1.md), including port 8765 and enabling HTTP access only for the luanti_ide mod. Keep the engine's security enabled. If the bridge is already configured, retain your existing publisher token rather than changing it unnecessarily. Keep the PowerShell process running. The reader token is optional, distinct and restricted to one read capability. Both tokens need at least 16 ASCII alphanumeric characters. Never commit secrets or put them in resource books.

## Publish from Luanti

1. Deploy or reconnect a headquarters using /hq.
2. Allocate survey offers; wait for terminal results.
3. Open /hqarchive and review the reports. Choose **Publish to local host**, or use /hqpublish. This deliberately shares up to eight latest report records (including in-world positions, goals and node samples) and retained outcome counts with the configured trusted host.
4. Chat confirms the host's sequence on success. If uncertain, inspect the host before attempting another publication. No automatic retries or periodic publishing.

## Consume from another local process

In a separate PowerShell session, set LUANTI_HQ_READER_TOKEN to the reader secret, not the publisher secret.

```powershell
$headers = @{Authorization = "Bearer $env:LUANTI_HQ_READER_TOKEN"}
$body = @{capability = "fleet.report_latest"; args = @{}} | ConvertTo-Json -Compress
Invoke-RestMethod -Method Post -Uri http://127.0.0.1:8765/v1/read -Headers $headers -ContentType "application/json" -Body $body | ConvertTo-Json -Depth 12
```

Python clients use a JSON POST to the same loopback URL with the same bearer header. For SWI-Prolog a local caller can use library(http/http_client) and library(http/http_json) with http_post/4, a JSON body and request_header('Authorization'=BearerHeader). Keep secrets outside source. An independently deployed website or VPS is not connected by this change. A separately authorised gateway/tunnel and an explicit privacy policy would be required. Do not expose the bridge directly to the internet.

## Contract

- Publisher: `POST /v1/invoke` with capability `fleet.report_publish` and args containing `report`, a valid `slf.hq_archive/1` snapshot.
- Reader: `POST /v1/read`, capability `fleet.report_latest`, args empty object.
- Both responses use the existing `{ok,result}` wrapper. Publish result contains sequence and SHA-256; latest result uses `slf.hq_mirror/1`, available, and when populated, sequence, received_unix_s, sha256, report.
- Before publication the mirror is unavailable. It keeps one latest snapshot in memory (not a live feed); the game's independent archive remains durable. Restart the host to discard the mirror. Restarting the host resets sequence. Re-publishing identical normalized data returns the existing sequence; an older snapshot can replace a newer one because publication is an explicit trusted operation.
- SHA-256 covers the host's compact sorted-key JSON encoding of the normalized report. It detects content equality; it is not a signature or evidence of the truth of a remote claim.
- The host checks schema, counts, record identity/uniqueness, numeric bounds, finite poses, arrival threshold, allowed terminal status and bounded samples. Unknown fields are not retained. No executable content is evaluated. A malformed report cannot replace the previous valid snapshot.
- The distinct reader token cannot invoke effects, enumerate capabilities, read files, use other capabilities or control machines. The original publisher token remains a trusted full-capability token. This is a single-publisher local mirror, not a multi-world identity or authorization system.

## Evidence and limits

Six new Python tests plus the four existing bridge tests passed in a local container, including live HTTP requests, reader scope, invalid report rejection, duplicate publication, defensive copies and Lua empty-array normalization. The publisher button and actual Luanti-to-host path still need an engine playtest. No external partner repo or live website was changed.

Next: a versioned scoped task-offer interface, stable world identities, explicit leases, independent evaluation of candidate controllers and evidence receipts. External systems should first demonstrate reading reports before requesting any motion.

## LAB-020 alternative
For persistent cross-machine receipt use [VPS evidence](VPS_EVIDENCE.md), same publish/read capabilities, dedicated SQLite receiver over SSH local forward. Do not run both transports on the same local port.

## LAB-021 compatibility

Luanti 5.10 can serialise a counter as `4.0`. The updated receiver validates the range and integral value, then normalises counters to integers before hashing. Update the local host with the game. The [engine panel](evidence/LAB-021.md) covers the loopback mirror. Remote deployment remains pending.
