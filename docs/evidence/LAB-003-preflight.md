# LAB-003 offline preflight
On 2026-12-09 the fabric.lua and assembly.lua modules were reconstructed in a temporary directory because direct GitHub clone was blocked by DNS. Git blob hashes matched the candidate exactly:
- fabric.lua f36496d531765c0d067c1f61fde0214353fc1aa1
- assembly.lua 98872f453e5b68d6764cc878dc2db5ef66d12e2f

Executed both modules' selftest functions with texlua. All 16 fabric checks and all 5 assembly checks passed (21/21). This verifies local deterministic dataflow, type checking, feedback, atomic tick rejection, snapshot restore including empty JSON collections, rigid-cluster compilation and invalid blueprint rejection. The earlier S02 interface test evidence is separate. This is not evidence of the Luanti integration, the formspecs, Windows tools, or the external bridge in this build. Runtime tests remain pending.
