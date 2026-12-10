# LAB-014 standalone evidence
Executed under texlua: 12/12 new composite checks passed. Git blobs verified for exact sources: cognition model 859b402a21da9511378745a166004aabeb136440; drive ec420bd3223d3350092ac117c5c264294ac54b1f; composite 79f64ace7bb98c965120732189ef0aa9a49d1ad6.
Reproduce: texlua tests/test_composites.lua.
64 deterministic evaluation trials, eight goals per condition/controller. Two commanded calibration turns per steering condition, shared by all controllers; no learning during evaluation. Evaluation actions exclude training.
| Steering | Controller | Selected memory | Reached | Actions | Mean residual |
|---|---|---|---:|---:|---:|
| Normal | fixed | fixed | 8/8 | 153 | 0.1352 |
| Normal | adaptive | adaptive | 8/8 | 153 | 0.1352 |
| Normal | recruited | fixed | 8/8 | 153 | 0.1352 |
| Normal | idle | fixed | 0/8 | 0 | 4.1213 |
| Reversed | fixed | fixed | 1/8 | 568 | 3.6213 |
| Reversed | adaptive | adaptive | 8/8 | 153 | 0.1352 |
| Reversed | recruited | adaptive | 8/8 | 153 | 0.1352 |
| Reversed | idle | fixed | 0/8 | 0 | 4.1213 |
These are deterministic reference simulator results, not physical or neural learning evidence. New engine startup/formspec/callbacks, tutorial, installer and actual body control have not been tested locally.
