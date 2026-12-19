---
name: dandori-task-work
description: Execute a ready dandori task from start to finish.
---
Work the selected task according to its acceptance criteria and linked design blocks.

1. Confirm the parent story or change has locked its tests, then start the task through the CLI before editing code.
2. Read the task's `Triage`, `Design detail`, `Work`, `Acceptance`, and inherited design blocks. Check the module design against actual callers before editing and surface conflicts before proceeding.
3. Implement and test the change without editing sealed sections or locked test files. Remove a declared standalone `@Tags(['pending'])` line only when the task passes; if a locked test itself is wrong, stop and ask the planner and owner for a committed correction and owner `approve-test` grant.
4. Record material design departures in the code-review `supplement`, or stop and promote to a plan if a change needs a fourth task.
5. Finish the task through the CLI with concrete verification evidence once its work is complete.
