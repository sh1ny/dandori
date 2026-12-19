---
name: dandori-closure
description: Verify acceptance and CI evidence before closing a story, epic, or plan.
---
Close a parent record only after its children and required gates are complete.

1. Confirm all child items are closed and acceptance criteria are met.
2. For reviewed stories, get a successful CI run for the pass-record head before committing the next story's code, or dispatch CI on a ref at that head.
3. Supply the exact CI run URL, run ID, attempt, checkout kind, tested commit SHA, and success conclusion when finishing a reviewed story.
4. Keep owner-only actions explicit; never accept or close a plan on the owner's behalf.
