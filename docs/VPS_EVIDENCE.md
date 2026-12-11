# LAB-020 — Durable VPS evidence

## Architecture decision and missing components

LAB-019 has a validated but volatile mirror and a persistent local archive. A reverse tunnel depends on the Windows host remaining online. Choose a dedicated loopback VPS receiver with an SSH local forward, rather than a public HTTP gateway or mandatory microservices. Reuse existing schema validation, registry and transport. Simulation authority stays in the game; receipt authority resides on the VPS. No game code or save migration.

Remaining gaps: globally scoped world identity and observation-time provenance; independent task registry and lifecycle; embodiment bindings and revocable actuator leases; deadline/clock semantics, reconciliation and connection status; independent evidence evaluators; candidate isolation and reviewed promotion; decentralised allocation and swarm experiments. A report is not a grant or proof of observational truth.

## Implemented

One operator-configured source per receiver, default windows-lab (not a verified world identity). Use one world per source until a world identity contract exists. Source and retention bound to database configuration. SQLite commits before acknowledgement. Retain up to 128 snapshots, monotonic sequence, receipt timestamp and normalized-report SHA-256. Consecutive identical snapshots reuse the last receipt; nonconsecutive older snapshots may be explicitly republished as new receipts. Do not sum overlapping snapshot counts; deduplicate task IDs within a source. Receipt time is not observation time. Latest-only HTTP API; no history API yet. Local archive and VPS are not one transaction.

Only fleet.report_publish and fleet.report_latest are registered. Separate restricted reader token. No workspace, mailbox, arbitrary code, actuator, NSR connection, public endpoint or nginx changes. The LAB-019 volatile local mirror remains available.

## VPS setup

From a fresh reviewed checkout, as root (or sudo), run:
```sh
sh tools/install-vps-evidence.sh
```
Requires Python 3.10+, systemd, unused loopback port 18765 and SSH local forwarding. Installer runs the new host tests, installs minimal root-owned modules in /opt/luanti-evidence, creates random distinct tokens in root-only /etc/luanti-evidence.env, installs resource-limited DynamicUser service with private persistent state. Refuses overwrite of existing installation. Stop earlier reverse tunnel if it occupies 18765. If interrupted, inspect files/service instead of deleting data or rerunning blindly.

```sh
systemctl status luanti-evidence --no-pager
ss -ltn | grep 18765
sh tools/read-vps-evidence.sh
```

Expect loopback listener and available:false before publication. Inspect credentials privately with cat /etc/luanti-evidence.env. Use only publisher token in Luanti. Do not share secrets in chat or logs.

## Windows

Use LAB-019 or later game. Close old Windows bridge if it occupies 8765. From extracted repo:
```powershell
powershell -NoProfile -File .\tools\Connect-VPS.ps1 -VpsHost 170.64.194.21
```
Or directly:
```powershell
ssh -N -T -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -L 127.0.0.1:8765:127.0.0.1:18765 root@170.64.194.21
```
Use your actual SSH host/user and verify host key normally. Leave terminal open. No Python host on Windows needed in this mode. In user-data minetest.conf merge luanti_ide into secure.http_mods (retain existing entries), set luanti_ide.port = 8765 and luanti_ide.token = VPS publisher token. Restart Luanti. If port occupied choose another local port and match setting. Keep mod security enabled.

## Acceptance

1. /labstatus, /hq deploy/reconnect, dispatch scouts, inspect /hqarchive. /hqpublish must confirm sequence.
2. VPS: sh tools/read-vps-evidence.sh. Compare source, sequence, digest and actual reports to game. Republish unchanged snapshot: same sequence.
3. Disconnect Windows. Read again on VPS. Restart service (systemctl restart luanti-evidence) and read again: same receipt. Reconnect and publish changed data: sequence increases.
4. Wrong or reader token cannot publish. If publication is uncertain inspect latest receipt before manual retry. Native play remains available offline.

Use journalctl -u luanti-evidence -n 40 --no-pager, tunnel output, redacted debug.txt. Do not send tokens. To stop receiving without deleting evidence: systemctl disable --now luanti-evidence. Back up state while service stopped. Actual systemd deployment, SSH and Luanti publisher still require operator acceptance. No production service accessed by this change. Formal architecture plugin Codex validation hooks unavailable; ordinary project documentation, separate requested implementation.

Next: actual SWI-Prolog or NSR read-only consumer, world references, independent task offers, then fenced control leases.

## Host preflight
4/4 new Python test cases passed against exact source hashes, including live HTTP and receiver/store reopening. See [preflight evidence](evidence/LAB-020-preflight.md). The installer includes an authenticated readiness check; no production deployment was run here.
