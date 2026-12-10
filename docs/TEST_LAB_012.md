# LAB-012 cumulative playtest
Previous LAB-011 pin: b92299c0f549f8baefaaf31b0605adfc4b012f6a.
Install/Update_Lab.bat from this extracted bundle; close Luanti first, back up your worlds, select exact user data directory. No Python required for native play. The installer verifies the new route files. Leave security enabled. Use singleplayer; existing save format retained.

1. Join a fresh disposable flat world, or use a backed-up existing one. Wait about 30 seconds. /labstatus, Refresh. PENDING on first boot for persistence is normal.
2. /os, /machines: deploy a rover; optionally operate with /pilot ID, hold Aux1 plus direction, /pilot off. /guide and inventory.
3. /routes: local increment 41 -> 42. The route and input remain selected during interactions. Disabled external routes reject objects; this is not a pause queue.
4. /pipeline: integer 20, increment, double, identity -> 42. Reverse first two steps -> 41. Use text with uppercase and identity. A mismatched type is rejected with partial trace. Pipelines are local/session-only, not mailbox transformations.
5. /embody: inspect the four reference conditions. Optional host: configure as docs/OBJECT_EXCHANGE.md; start mailbox polling from /routes. Use python -m bridge.exchange_probe --destination demo --ack to test 41 -> 42 through the actual game, or omit --ack to retain result. Use a dedicated test destination. Do not send tokens.
6. Exit normally, reopen, exit, return debug.txt. Screenshots optional. If setup fails, send latest setup log, not world data.

Evidence: nine standalone pipeline assertions passed under texlua; tested blob a6e767ceee565228670c83a5e7d12864d0e33737. New formspec, engine startup, host probe, and Windows installer still require runtime verification. No new physical packets or live NSR integration claimed.

## Audit priorities
The main integration gaps remain: actual engine regression after LAB-003, durable project-specific graphs and routing topology, physical packet projections, general reusable formspec widgets, and per-process authentication/authorized webhooks. Machines remain kinematic, not rideable physics bodies. Existing shared token grants all operations; keep bridge loopback-only. Prioritize evidence and fixing failures before enabling larger external deployments.

## Vision
Construct entire spatial processing networks with reusable ingress, transformation and egress stations; give the same contracts to NSR controllers, native processes and authorized external programs.
