---
name: dandori-code-submit
description: Submit committed story or change code for review and apply fixes.
---
Submit committed code for review once all child tasks are done or dropped.

1. Confirm the unit's tests are locked, at least one child task is done, and no child task remains live.
2. Commit all code changes and pass the fixed base commit SHA and current HEAD candidate SHA to `submit-code`. Locked test paths must match the manifest, allowing only exact declared pending-line deletion or an owner-approved replacement.
3. Supply any required design `supplement` if cumulative diff signals or hits raise light work to full tier.
4. For an unaccepted change whose counted diff crosses its pinned acceptance minimum, `submit-code` pauses in `awaiting-code-acceptance` for owner `accept` bound to the candidate. Withdraw to `fixing` before moving HEAD or asking the owner to run `approve-test`; withdrawal keeps the raise and acceptance debt.
5. If review requests changes, fix the reported blockers on committed code, withdraw or revise if the tree moved, and resubmit until the review passes or handoff is required.
