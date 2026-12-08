# S01-002 — automatic-first playtest
Prior S01-001 logs showed 5/5 prepare and 1/3 restart checks, including restoration of memory-1 revision 1 value 42. Two checks were not attempted; no failures observed. The new build runs these automatically using the production operations.

Close Luanti. Update the game folder (not the world) using this bundle. Reopen the same **IDE-001** world used for S01. Wait for the automatic result in chat. No commands or manual data entry required. Right-click the gold memory block and press Confirm interface once if the form is readable. If you cannot find or open it, tell us. Close normally and send debug.txt. Optional /labauto displays the automatic summary.

Expected S01 automatic result: 10/10 PASS if the existing checkpoint is present and loaded. S00 auto_regression PASS independently. A fresh world without a checkpoint reports restart pending; reopen it once to complete the checkpoint check. The suite avoids altering the existing saved object; temporary fixture IDs consume the ordinary allocator sequence. It retains one dedicated checkpoint fixture only in a world with no previous checkpoint. If a fixture cannot safely be placed, reports pending rather than overwriting terrain. No need to remove old log data. A human interface button is separately logged; it does not prove comprehension, so mention anything unclear.

No further development stage is validated by this build. See AUTOMATIC_TESTING.md.
