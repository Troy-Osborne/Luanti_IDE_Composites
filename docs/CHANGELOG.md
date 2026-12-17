# Development history and evidence

The [previous cumulative README](https://github.com/Troy-Osborne/Luanti_IDE_Composites/blob/a1889fa82430a027aad77dc62d3e48bea2d2875f/README.md) is retained in Git history.

| Stage | Scope | Evidence or instructions |
|---|---|---|
| S00–S01 | Foundation and memory | [S00](evidence/S00-001.md), [S01](evidence/S01-002.md) |
| S02–003 | Interfaces, signal graphs, topology | [LAB-003](TEST_LAB_003.md) |
| 004–006 | Desktop, bindings, constructor | [LAB-006](TEST_LAB_006.md) |
| 007–008 | Typed panels and packets | [LAB-008](TEST_LAB_008.md) |
| 009 | Machines, game and diagnostics | [LAB-009](TEST_LAB_009.md) |
| 010 | Pilot and reference embodiment | [LAB-010](TEST_LAB_010.md) |
| 011–012 | Mailbox and pipeline | [LAB-012](TEST_LAB_012.md), [exchange](OBJECT_EXCHANGE.md) |
| 013 | Tutorial, guided construction, cognition | [LAB-013](TEST_LAB_013.md) |
| 014 | Typed recipes and 64 reference trials | [LAB-014](TEST_LAB_014.md) |
| 015 | Persistent per-body cognitive checkpoints | [LAB-015](TEST_LAB_015.md) |

Standalone assertions, simulated trials, actual engine checks and human usability confirmations are different evidence categories. Recent engine integrations remain incompletely verified. The Emergent Spatial Cognition documentation revision introduces no executable changes or new test claims.

## LAB-016
Four new kinematic showcase recipes, ID-free fleet gallery and a fix for field-only machine form events. [Playtest](TEST_LAB_016.md). 17/17 standalone machine assertions passed; engine validation pending.

## LAB-017 — Mobile headquarters
Three-body formation deployment, landship contextual mission board, bounded local scout dispatch and observed result reports. [Playtest](TEST_LAB_017.md) · [Design](HEADQUARTERS.md). 10 standalone assertions and four orientation trials passed; actual engine integration pending. External controllers not connected.

## LAB-018 — Fieldwork and accumulated evidence
Deterministic two-worker offer allocation, endpoint terrain samples and persistent bounded terminal reports with native read capability. [Playtest](TEST_LAB_018.md) · [Fieldwork](FIELDWORK.md). 13 standalone assertions passed; engine runtime and restart pending.

## LAB-019 — Read-only evidence exchange
Optional loopback HQ snapshot mirror, explicit in-game publish action, independent restricted reader token and versioned JSON. [Playtest](TEST_LAB_019.md) · [Integration](HQ_REPORT_BRIDGE.md). Six new and four existing host tests passed; engine publication pending.

## LAB-020 — Durable VPS evidence
Dedicated restricted receiver, SQLite receipts, bounded retention and Debian/Windows scripts. [Architecture review and deployment](VPS_EVIDENCE.md). Game unchanged from LAB-019; 4/4 host tests passed ([preflight](evidence/LAB-020-preflight.md)); real VPS/Windows acceptance pending.

## LAB-021 · Resident control and assembly

The [landship lab](TEST_LAB_021.md) adds two calibration memories, explicit handover, bounded local or NSR proposals and reusable assembly recipes. The bridge now accepts whole-number Lua counters. [Engine results and outstanding acceptance](evidence/LAB-021.md).
