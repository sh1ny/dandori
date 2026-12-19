---
name: dandori-closure
description: Verify acceptance, locked tests, and CI evidence before closing work.
---
Close a parent record only after its children and required gates are complete.

1. Confirm all child items are closed and acceptance criteria are met.
2. For reviewed stories and changes, ensure locked tests match both the reviewed and tested trees with declared pending markers removed, and get a successful CI run for the matching tree before committing the next unit's code.
3. Supply the exact CI run URL, run ID, attempt, checkout kind, tested commit SHA, and success conclusion when finishing a reviewed story or change.
4. Keep owner-only actions explicit (`accept`, `approve-test`, `drop`, and plan closure); never confirm on the owner's behalf.
