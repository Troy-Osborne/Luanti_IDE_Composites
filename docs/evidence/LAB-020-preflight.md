# LAB-020 host preflight

Executed in the development container on 12 December 2026 Brisbane time: python3 -m unittest discover -s tests -p test_evidence_vps.py -v. Four of four test cases passed (0.585 s). Live local HTTP requests exercised publisher and reader authentication, denial of reader writes/catalog/other capabilities, missing initial state, publication and read after closing/reopening the server and store. Separate tests exercised retention, consecutive duplicate receipt, changed report, source and retention mismatch, invalid report preservation, stored digest mismatch and SQL failure.

Git blob hashes of all reproduced executable sources/test matched the candidate:
- bridge/evidence_vps.py: 88d11f8aab032cc1d18a53a511f32e58caedabfb
- tests/test_evidence_vps.py: e4f5b9a38fa220df73cb66c623c9da812773d66a
- bridge/capabilities.py: 394bf68b585877b766e46fcb5ffae9cf29e41e63
- bridge/hq_reports.py: 83abce5bd472775742433fc881f82fe9c0851df4
- bridge/server.py: c659a3e1a6aa96b1ef3285e002628ebfb8ab00a9

The container could not directly clone GitHub (DNS), so these files were reproduced from the fetched source and verified with git hash-object before execution. No Luanti, Windows SSH, real VPS systemd deployment, SSH link or physical machine test was performed. No whole-repository regression was performed. The actual receipt gate is the operator acceptance sequence in [VPS evidence](../VPS_EVIDENCE.md).
