---
name: dandori-correctness
description: Review committed story changes for functional correctness and edge cases.
---
Trace the behavior a caller observes across both success and failure paths.

1. Check each changed path against the story acceptance criteria, error handling, and boundary inputs.
2. Verify that failed or rejected operations leave stored state unchanged with no partial writes.
3. If a changed callee breaks an unchanged caller on round one, cite the changed line in the callee and describe the caller failure in the scenario.
4. Report every concrete defect with a reproducible trigger and observable effect; treat style preferences as nonblocking advice.
