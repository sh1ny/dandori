# Recipes

[Docs](index.md)

These recipes assume the [default workflow](default-workflow.md). Replace uppercase placeholders with real IDs, names, files, and revisions. Use [show](commands.md#show) with `--json` to read `data.revision` immediately before a write. Include [agent identity](commands.md#options-shared-by-write-commands) when an agent acts for a person.

## Revise a returned plan

Start with a reviewer request. The plan is back in `draft`. If it is still in `review`, ask the reviewer about the outstanding verdict before changing it. If it already passed, [revise](commands.md#revise) first.

1. Read the finding and its cited lines. Save the corrected section body without the heading in `what.md`.
2. Run `dandori replace PLAN --person NAME --revision REV --section What --text-file what.md`.
3. Check the result with `dandori show PLAN --json`. Use its new revision in `dandori submit PLAN --person NAME --revision NEWREV`.
4. Ask the independent reviewer to open [the new packet](commands.md#review) and address the earlier findings. If a report is rejected, check that it names the current round and revision.

## Recover from a stale revision

When [replace](commands.md#replace) refuses an outdated revision, keep your input file. Read `dandori show ID --json` again. Compare your intended change with `data.text` and reconcile any intervening edits. Check whether the section is still editable. Preview the revised command with `--dry-run`, then repeat without it. Inspect the result. If the item changed again, repeat the comparison, not just the write. [The walkthrough](examples/walkthrough.py) checks that the failed write leaves the newer revision intact.

## Unblock a task

Start with a blocked task. Read its reason and check the ancestors in `data.context.ancestors`. Ask the relevant assignees to [resume](commands.md#resume) blocked parents from the top down. Once the impediment is gone, run `dandori resume TASK --person NAME --revision REV` as the assignee.

Check the returned status. If it is `active`, continue work. If it is `open`, check the prerequisites and [start](commands.md#start) it with the new revision. If it stays unavailable, inspect the dependency statuses rather than dropping the prerequisite.

## Submit a story for code review

Start with a story whose tasks are all closed and at least one is done. Work in the project's Git checkout. Commit the changes first. Uncommitted edits are not part of the review.

1. Choose the commit just before the story began. Resolve it to a full SHA. Get the candidate with `git rev-parse HEAD`. Keep both commits available locally.
2. Save a JSON object in `submission.json` with `base` and `candidate` set to those two strings. See [submit-code](commands.md#submit-code) for extra fields when risk increases.
3. As the assignee, run `dandori submit-code STORY --person NAME --revision REV --text-file submission.json`. If Dandori asks for missing design blocks, add them to `supplement` and preview again. Do not lower the task rating.
4. In `review`, use `dandori code-review STORY --json` to find required roles. Give each reviewer [their packet](commands.md#code-review). The lead collects one report per role for [request-code](commands.md#request-code) or [pass-code](commands.md#pass-code).
5. If the tree changed before the verdict, [withdraw](commands.md#withdraw-code). After a pass, [revise](commands.md#revise-code) instead. Check the resulting state. In `fixing`, commit fixes and resubmit with the original base and new candidate. In `handoff`, wait for the owner.
6. In `reviewed`, collect [CI evidence](commands.md#finish) and finish the story. Check that the result says `done`. If the tested tree differs, find the run for the reviewed tree or submit the new code for review.

## Install, configure, and remove project setup

Start in a project whose [skill sources](workflow-reference.md#skills) you trust. Preview before writing:

```sh
dandori setup --agent codex --dry-run --json
dandori setup --agent codex --json
```

Inspect `data.destinations`, `data.instructions`, and `data.localFiles` before applying. Setup installs the active workflow's pinned skills, manages one `<!-- dandori:begin -->` ... `<!-- dandori:end -->` block in `AGENTS.md`, and records checkout-local ownership in `.dandori-setup.json` (do not commit `.dandori-setup.json`).

- **Claude Code session hook.** Explicit `--agent claude` adds one local `SessionStart` hook (`dandori prime --session`) to `.claude/settings.local.json`, which stays local and out of Git. Run `dandori setup --agent claude --no-session-hook` to remove the hook and keep it disabled across future upgrades, and run `dandori setup --agent claude --session-hook` to restore it.
- **Clones and worktrees.** Commit `AGENTS.md` with the repository. In a fresh clone without `.dandori-setup.json`, setup recognizes the shipped block across LF and CRLF line endings and adopts it without touching surrounding text.
- **Conflicts and recovery.** If setup reports a local edit or malformed marker, save or revert the edit and retry. After an interrupted install or uninstall, do not delete `.dandori-skills-setup-journal.json`; re-run the same command so Dandori can recover safely.
- **Project-wide uninstall.** Run `dandori setup --uninstall --dry-run` and then `dandori setup --uninstall`. Uninstall removes only receipt-owned skills, the recognized `AGENTS.md` block, the owned Claude hook, and `.dandori-setup.json`. It works even if `.dandori/workflow.yaml` is missing or broken, and leaves user files and your saved account person preference intact.

Next: [Default workflow](default-workflow.md) · [Commands](commands.md) · [Workflow reference](workflow-reference.md)
