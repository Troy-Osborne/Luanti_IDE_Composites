# LAB-019 — Read-only evidence exchange

Previous candidate: [LAB-018](https://github.com/Troy-Osborne/Luanti_IDE_Composites/archive/378cfe1a64a7a9b52573d51e4d852629c50341f3.zip). Back up worlds, close Luanti, extract and run Update_Lab.bat or Install_Lab.bat. Native play requires no new dependencies or save migration.

1. Follow [LAB-018](TEST_LAB_018.md) for a local headquarters dispatch and archive inspection.
2. Optional: follow [HQ report bridge](HQ_REPORT_BRIDGE.md) to start the Python host with --hq-reports and distinct publisher and reader secrets.
3. In /hqarchive select Publish to local host. Confirm chat reports a sequence. Read the snapshot from a separate process using the restricted token. Compare the report with the visible archive. Publish the same snapshot again; sequence should remain unchanged.
4. Run `python -m unittest discover -s tests -p test_hq_reports.py -v` and `python -m unittest discover -s tests -p test_bridge.py -v`.
5. Stop the bridge and verify native play continues; publication should be unavailable or uncertain, never silently retried. Restart host: mirror unavailable until explicitly republished. World archive remains separate.

The six new host tests and four existing host tests passed. Actual Luanti publisher callback, interface, Windows installer and end-to-end game publication remain unverified. External control is not implemented; report readers cannot move any body. No full-project regression was run.
