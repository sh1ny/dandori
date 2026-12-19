---
name: dandori-code-submit
description: Submit committed story changes for code review and apply fixes.
---
Submit committed story code for review once all child tasks are done or dropped.

1. Confirm at least one child task is done and no child task remains live.
2. Commit all story changes and pass the fixed base commit SHA and current HEAD candidate SHA to `submit-code`.
3. Supply any required story design supplement if the cumulative diff raises light work to full tier.
4. If review requests changes, fix the reported blockers on committed code, withdraw or revise if the tree moved, and resubmit until the review passes or handoff is required.
