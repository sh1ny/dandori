---
name: dandori-closure
description: Verify acceptance, locked tests, and CI evidence before closing work.
---
Close a parent record only after its children and required gates are complete.

1. Confirm all child items are closed and acceptance criteria are met.
2. For reviewed stories and changes, ensure locked tests match both the reviewed and tested trees (including identical retired-suite sets) with declared pending markers removed, and get a successful CI run for the matching tree before committing the next unit's code.
3. Inspect the actual CI run's selection summary before using it as closure evidence. Because `.dandori` records are excluded from reviewed tree equality, an earlier green run may have skipped a now-done task's suites. Refuse any run that skipped one of the unit's suites; commit task completion first and obtain a fresh green CI run where those suites actually ran.
4. Supply the exact CI run URL, run ID, attempt, checkout kind, tested commit SHA, and success conclusion when finishing a reviewed story or change.
5. Keep owner-only actions explicit (`accept`, `approve-test`, `drop`, and plan closure); never confirm on the owner's behalf.
