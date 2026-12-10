# Fieldwork: tasks become reusable evidence

LAB-018 extends the local headquarters into an accumulating worksite. A completed assignment is no longer only a movement result: it may contain sampled world-state facts. Terminal records also retain failure/cancellation and the last confirmed observation.

## Current contracts
Two candidate goals are generated from observed scout states. The allocator computes a bounded estimated action cost (ceil(distance/.5) + ceil(abs(bearing)/.15)), checks both one-to-one assignments, and chooses the feasible minimum. Ties prefer the first ordering. It does not predict obstacles and cannot grant authority; existing revision, range, obstruction and stop checks remain authoritative. This is a baseline for later decentralised auctions.

Each terminal report carries task ID, headquarters and body ID, offer, status, reason, confirmed action count, estimated cost, revision, last confirmed position, yaw, target and at most five node samples. Successful arrival must meet the .4 node threshold and target height; a failed or cancelled record cannot contain survey samples. "Complete" means the navigation task reached its goal, not that every sample was available. Sampling does not modify terrain.

The separate mod-storage key hq_field_reports_v1 retains the latest 64 world-wide terminal reports, in append order, with an eviction counter. Duplicate retained IDs with identical content are idempotent; conflicts reject. IDs that have aged out are not deduplicated. Reads return defensive validated copies, up to eight newest reports and counts by status for a connected nearby headquarters. Archive writes are verified by readback but are not atomic with the earlier machine movement; an uncertain write disables further archive writes. Active jobs are not persisted.

Native read-only `fleet.hq_archive` (same player context as `fleet.hq_status`) returns schema `slf.hq_archive/1`. It is not an HTTP endpoint or an external controller grant. No credentials are saved. External report access requires an explicit reviewed adapter.

## Next research
- Independent task identity and publication: permit actors to offer work independently of the initial body pose.
- Compare central matching with local negotiation, marker-mediated discovery and decentralised assignment under identical action and message budgets.
- Replace simulated cost estimates with evidence from repeated assignments and test held-out transfer.
- Expand endpoint samples into typed sensor readings and explicit observation freshness, then add safe read-only cross-project exchange.
- Let Civilization of Minds create simulated offers and receive evidence; let NSR propose a controller in a finite isolated fixture. Do not equate the current cost matcher with a market or neural cognition.

[Playtest](TEST_LAB_018.md) · [Architecture](HEADQUARTERS.md).
