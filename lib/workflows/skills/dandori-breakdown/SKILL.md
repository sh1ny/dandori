---
name: dandori-breakdown
description: Break an accepted plan into epics, stories, and tasks and lock baseline tests.
---
Break down the accepted plan using the CLI without altering the accepted plan text.

1. Create epics, stories, and tasks linked to the accepted plan's design blocks (including any `modules` block).
2. For each task, inspect the code in that task's scope and complete its `Triage` section, `Design detail` section, and `complexity` rating. Reference an accepted plan design block only when the block key matches and is listed in `--design`; otherwise provide local detail.
3. Order dependencies so `dandori next` selects ready work cleanly.
4. Before task work starts on a story or released change, write failing tests covering the unit's observable interfaces, commit them, and run `lock-tests` as the unit's author against that exact commit.
   - Bind every file entry (including helpers) to its direct child task using `"task": "<full task ID>"`. Split suites by task when tasks become ready separately.
   - Add new red test suites in the lock commit itself so `lock-tests` seals `introduced: true`. Put new red cases for an existing area in a separate new sibling suite beside the existing passing file; never move old tests into a new suite. Pre-existing files remain lockable for integrity and always run in CI.
   - Supply sorted test paths (including any 1-based `pendingLine` for a standalone `@Tags(['pending'])` line) and `red` evidence, or an explicit empty file list with a concrete `reason`.
5. Adding a later task to an open locked story preserves its test manifest. Generated tasks under a change come from its `Work` bullets and cannot be manually created or scope-edited.
