# LAB-014 — Research nursery and typed cognitive recipes
Previous pin e9355cc591f189e1e5f6f213971a044065881361. Install or update the cumulative game as before. Back up worlds. No additional native dependencies or save migration. Read TEST_LAB_013.md for the tutorial and guided construction workflows.

## First session
1. Wait for automatic tests and the initial tutorial. Open /labstatus; inspect COGNITION and COMPOSITES.
2. /build: select rover or mech or crane, optional compatible attachment, save, deploy. Close the form and look at the machine.
3. /cognition: choose nearby machine, set target ahead, Probe turn twice, Recruit from evidence, Decision step. Release any pilot first. Reverse steering resets calibration evidence; probe twice again, recruit and step. Each action is manual, revision-checked and obstruction-checked.
4. /nursery: review or repeat the 64 reference trials. No real objects move in this study. Compare normal/reversed steering, fixed/adaptive/recruited/idle controllers. Calibration data is frozen during evaluation; target set is deterministic and deliberately small. Recruitment is an explicit rule choosing one of two known modules, not discovery of new neural circuits. No claim of live NSR integration.
5. Exit normally, rejoin, return debug.txt. Engine integration, formspec rendering and installer still need playtest.

## Trusted Lua API
lab_cognition.catalog() returns copied typed component descriptors.
lab_cognition.compile(recipe) validates an ordered four-component recipe, e.g.
{"bearing","adaptive","seek","discrete_drive"}
lab_cognition.new_memory() returns empty calibration state.
lab_cognition.observe_turn(memory, action, before_yaw, after_yaw) returns a new state.
lab_cognition.recruit(memory) returns a supported recipe or insufficient evidence.
lab_cognition.decide(recipe,memory,observation) returns a proposed action only, never a mutation permission.
The recipes currently compile only a linear four-role chain and delegate execution to the existing checked policy. This is not an arbitrary graph executor or a user code evaluator. All actual movement uses existing machine authority and revision checks. Memory remains session-local. No remote actions.

## Evidence and next step
See evidence/LAB-014-preflight.md. Next: persist controller recipes with versioned identities, add local sensor ports and trace export, then a supervised NSR controller adapter against the same reference conditions. Grow an extensible component catalog only when each new module has a declared observable contract.
