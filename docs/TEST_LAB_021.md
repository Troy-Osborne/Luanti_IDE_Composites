# LAB-021 · Landship research lab

The [round report](evidence/LAB-021.md) separates engine results from reference studies. This is a singleplayer development candidate based on LAB-020. Back up the world with the game closed. Use a disposable flat world for the first trial. Native play, including both resident memories and manual assembly, needs only Luanti.

## A first experiment

1. Face clear ground and deploy or reconnect the landship in `/hq`. Stay within 12 nodes of the HQ and the body. Finish survey assignments and release `/pilot off`. Open **Research lab** on the landship or type `/inhabit`.
2. Select **iris**, **alpha**, **adaptive**, **reversed**, **west**. **Bind** cancels the old binding and gives the new body a goal two nodes forward and one to the side. West and east are relative to the starting pose. Dropdown changes take effect only on Bind. Check the active line.
3. **Probe and save** performs two checked turns and replaces this mind's calibration. **Step** allows one decision. **Run up to 12** allows a bounded sequence. Closing leaves the authorised run active. **Release control** or `/hqstop` cancels it. Read the terminal reason in chat or refresh. A stop short of the target is a failure.
4. Bind iris to beta with the **same steering** and east offset. Run without probing. Then try the opposite steering. Observe how old calibration can become a liability. Probe again to replace it. Choose **reed** for a separate memory. Use **fixed** to ignore calibration, **idle** as a negative control, or **nsr** with the optional peer below. For a matched comparison use the automated panel because re-binding after motion changes the starting pose.
5. With a body bound, choose **Next design** to inspect branch combinations locally, or **Ask NSR** then **Refresh**. The task asks for a moving tool on a body of at most ten parts. **Save design** stores only the reviewed preview. Preserve the d-ID. Turn away from the fleet, enter that design ID in `/machines` and deploy ahead in the fourth slot. Select the new m-ID. For a mast try joint `pod_scanner`, amount 1, then **Move joint**. For a turret try `pod_extension`. Check the saved joint after a normal restart.
6. Reconnect in `/hq` after restart. The lab starts unbound. Select the new machine ID, bind iris, verify the source of the restored calibration, then run. Pack via `/machines` to free the slot. Packing retains the design. Check **Resident control and assembly** in `/labstatus` and see `/guide` for the lab lesson.

Human acceptance still includes reaching the controls, checking labels and readability, watching the actual projection, and trying Stop while a run is visible. The scripted player sends form fields directly.

## Optional NSR setup

Use a trusted local checkout of NeuromorphicScheduleReasoner at `a6e078290c06a5758092462e4dbf6380a741f58a`. The checkout supplies executable Python and requires separate access. Review it before adding it to the host process. The bridge imports its embodiment bench and conditional microcircuits. No project source is vendored. Never add an experimental candidate directory to the host search path.

Follow [bridge configuration](BRIDGE_V1.md) for the existing publisher token and `secure.http_mods = luanti_ide`. Keep mod security enabled. From this repository, with the trusted peer in a sibling directory and the token already set, use one of the following commands.

~~~sh
PYTHONPATH=../NeuromorphicScheduleReasoner python -B -m bridge.server --nsr --hq-reports
~~~

~~~powershell
$env:PYTHONPATH = (Resolve-Path ..\NeuromorphicScheduleReasoner).Path
python -B -m bridge.server --nsr --hq-reports
~~~

Use one bridge on the configured loopback port. The HQ report mirror is optional. Only explicit publication sends surveys. NSR reads use the owner's existing channel. A restricted report reader cannot call the proposer. The remote evidence receiver has no proposal capability. No HTTP access, missing approval, a busy bridge or an invalid reply ends the attempt. There is no retry or automatic fallback. Native choices remain available.

## Contract and ownership

| Boundary | Fields or rule |
|---|---|
| Observation | `slf.observation/1`, single-use ticket, task. Seek carries world-local mind and body, body revision, horizontal distance in nodes, signed relative bearing in radians and measured right/left yaw deltas in radians. Positive yaw corresponds to the existing right action. No steering intervention flag reaches the policy. |
| Proposal | `slf.proposal/1` and the same ticket, plus exactly one action (left, right, forward, stop) or one construction choice. No caller-supplied target, amount, script, channel or authority. |
| Execution | One binding per local operator. Each explicit run grants up to 12 moves over 20 seconds, with a 3.5-second receiver deadline per request. A quarter-second delay follows confirmed moves. The engine HTTP timeout is three seconds. A matching pending ticket is consumed before actuation. |
| Fencing | Bind, release, leave, pilot, fleet changes and mission dispatch revoke old grants. The world checks HQ/body identity, revisions, range and availability again before action. The existing guided step owns sampled obstruction, protection, persistence and projection. A stale callback cannot consume a replacement ticket. |
| Persistence | Separate keys `inhabit_v1_iris` and `inhabit_v1_reed` store only validated probe evidence, source body and revision. Previous per-body cognition checkpoints are unchanged. No grants, active goals or executable payloads persist. World copies duplicate these local identities. |
| Construction | Compose sends only ordered part counts and moving-tool flags, at most eight candidates. The host fits a two-input gate for the two requirements and selects the smallest qualifying entry, breaking ties by order. Zero means abstain. Luanti independently checks eligibility. The operator must review, save and deploy separately. |
| Evidence | `INHABIT` events record binding, ticket, observation, proposal outcome, elapsed microseconds, applied motion, before/after, calibration, release, recipe and design ID. Keep logs for lineage. The design alone stores geometry. The HQ archive remains survey-only. |

The existing manual workshop, guided mobile crane and resident proposals now use `lab_machines/recipe.lua`. A version-1 recipe names a base and up to eight ordered mounts. Each mount names a source, optional branch root, parent part, parent anchor, child anchor and prefix. The resolver supplies trusted saved blueprints or presets. For example, the lab can assemble this data with no new part geometry.

~~~json
{"version":1,"base":"rover","mounts":[{"source":"skiff","root":"mast","parent":"cab","anchor":"top","child_anchor":"bottom","prefix":"pod"}]}
~~~

The compiler copies the selected descendant tree, aligns anchors via the existing compositor and revalidates the 32-part rooted tree. The evaluator compares tool pose at rest and at unit joint input. There is no guarantee of internal clearance, load capacity or sensor function. The recipe API is for trusted Lua. The native workshop accepts named designs. An arbitrary JSON import endpoint is outside this round.

## Reproduce

Run from the checkout with Lua 5.4, Python 3.10+ and, for engine checks, the Luanti client with curl, Xvfb and fontconfig. The output directory must be new. The runner creates private disposable worlds, temporary credentials and a loopback server, waits for process exit before copying or reopening any world, retains logs and removes the temporary worlds. Keep these logs private until reviewed.

~~~sh
for t in tests/*.lua; do lua5.4 "$t" || exit 1; done
export PYTHONPATH="$(realpath ../NeuromorphicScheduleReasoner)"
NSR_TEST=1 python -B -m unittest discover -s tests -v
xvfb-run -a python -B -m tools.verify_inhabitation ../lab021-results
PYTHONPATH="$PYTHONPATH:$(realpath ../CommonsRelay)" python -B -m tools.verify_steering
~~~

To replay only the retained evidence without an engine or peer, run `python -B -m unittest discover -s tests -p test_inhabit_evidence.py`.

The final command in the block additionally requires trusted CommonsRelay R0 at `86ad120b4dd7d1dd553593e524c77333c6912e2c`. It checks a synthetic truth table offline. No jobs leave the computer. The eight separate PrismPulse socket checks need `PRISM_IPC_SOURCE` as described in [the adapter guide](PRISMPULSE_ADAPTER.md).

For rollback, release control, close Luanti, stop the optional bridge and restore the game and bridge from `d08b2c2a31493cdd9f64682d81cabe111b418e4e`. Older versions ignore the two new keys. For an exact pre-experiment state restore the backup, since downgrading code leaves saved movement and new designs in place.
