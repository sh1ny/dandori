---
name: dandori
description: Orient an agent in a Dandori project for planning, checking what's next, reviewing work, and handing off owner decisions.
---
Start every Dandori request by running `dandori prime` (or `dandori prime --json`).

1. Check the resolved person and `personSource`. If the source is `ask`, ask the person which name to use before running any write, and offer `dandori setup --default-person <NAME>` to save it for their account.
2. Follow the rules in the briefing: use the `dandori` CLI for every record change, pass bodies through a file or stdin, identify delegated writes with `--person` and `--agent`, never edit record files or seals by hand, and stop on refusals.
3. Inspect the relevant item with `dandori show <ID>` and follow the step skill named for its current status. Use `dandori next` when selecting ready tasks to work on.
4. For items in review, run the read command shown in `prime` as an independent reviewer before recording any verdict. Never review or pass your own work.
5. Never run or confirm a person-only decision such as `accept` or `approve-test`. Show the person `dandori approval-request <ID>` and hand them the exact terminal command to run themselves.
