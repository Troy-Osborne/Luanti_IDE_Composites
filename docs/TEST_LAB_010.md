# LAB-010: pilot and embodiment lab
Cumulative candidate, previous LAB-009 diagnostics build retained at 739b28c523fce56bf265f05748132aaa038fbc6f. No new dependencies, no new save format. Back up worlds; update only game folder. Existing automatic suites still run. Wait about 30 seconds and open /labstatus.

## Try operating a machine
1. /machines, New design (rover), Deploy ahead in clear space. Close the form. Note the machine ID (m...).
2. /pilot m2 (replace m2 with its ID). Hold the configured Aux1 key (usually E) and movement keys. Up/down drive; left/right turn. The avatar still moves normally; this is not riding. Release Aux1 to pause. /pilot off cancels. No action unless armed and enabled.
3. /navigate m2 X Z specifies a nearby world-coordinate target, within 8 nodes of that machine. Hold Aux1 (without movement keys) for conventional feedback navigation. F5 may show position depending on engine/debug settings. If blocked, out of range, stale or idle, the lease ends; it never clears terrain. Each lease allows up to 80 actions and no more than 2.5 actions/s. Pilot stops on restart.
4. /embody shows 32 deterministic reference trials, four conditions over eight fixed targets; no terrain or neural network. It uses the same discrete motion rule as the game. The reference controller is not NSR. /labstatus lists its 11 automatic assertions. UI reachability, actual key input, movement in-world, Windows setup and host integration remain unverified here.
5. Close and reopen the world once, send debug.txt, with any screenshots if helpful. All previous LAB-009 tests remain in place. No need to reproduce the 32 trials manually.

## Developer contract
drive.lua exposes advance(position,yaw,action), observe(position,yaw,goal), choose(observation), keys(control), campaign() and selftest(). Machine observe(name,id) is a trusted Lua read-only API with proximity and local-world checks. The returned copy contains revision, position, yaw and current explicitly set joint controls. It does not grant remote actuation. All real motion goes through existing revisioned operate() and sampled obstruction checks. No general collision solver or passenger physics.

## Evidence
11 pure Lua assertions and 32 reference trials executed under texlua before publication. Accurate 8/8, mirrored 1/8, reversed 1/8, idle 0/8. Reference conditions have identical fixed target sets and maximum action budget. Not a statistical generalization or real NSR result. Source hash checked separately. No Luanti runtime on developer machine. 

## Vision
A machine should be an inhabitable body with interchangeable control contracts. Next add local spatial sensors, selected joint telemetry, controllable experiments, and explicit supervised NSR adapters; then replace kinematic backends with measured physics without changing the observable contracts. The OS remains a world you operate from within.
