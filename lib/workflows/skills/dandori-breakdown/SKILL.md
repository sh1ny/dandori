---
name: dandori-breakdown
description: Break an accepted dandori plan into epics, stories, and triaged tasks.
---
Break down the accepted plan using the CLI without altering the accepted plan text.

1. Create epics, stories, and tasks linked to the accepted plan's design blocks.
2. For each task, inspect the code in that task's scope and complete its `Triage` section, `Design detail` section, and `complexity` rating.
3. Reference an accepted plan design block only when the block key matches and is listed in `--design`; otherwise provide local detail.
4. Order dependencies so `dandori next` selects ready work cleanly.
