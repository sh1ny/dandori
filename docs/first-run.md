# First run

[Docs](index.md)

This walkthrough takes you from an unconfigured project to an accepted plan, finished work, and a clean uninstall. Make sure `dandori` is on your `PATH` ([Install Dandori](install.md)).

## 1. Bootstrap before any skill exists

Open your agent in a project directory and say:

> "Set up Dandori here."

The agent checks the project without creating `.dandori/`, sees that no person name is saved yet, and shows a preview of the skills, the `AGENTS.md` block, and the local files Dandori will add.

Decide which agent targets to configure and what name to save for your account. Approve applying setup.

## 2. Plan a feature or make a quick change

Say:

> "Plan replacing the ambiguous export button label."

For a small, self-contained fix, say:

> "Create a quick change for X."

The agent creates a draft record in `.dandori/` and shows the new ID, status, and summary. Read the draft and tell the agent to adjust anything that does not match your intent.

## 3. Ask what's next and request independent review

Start a fresh session or ask:

> "What's next?"

The agent reports that the draft plan is ready for review. Tell it:

> "Submit the plan and have an independent reviewer review it."

An independent reviewer inspects the submitted plan and returns either blocking findings or a pass with optional advice. If blockers come back, decide how to revise the draft and send it back for review.

## 4. Inspect advice and accept at a terminal

When the plan has passed review, ask what's next or say:

> "I accept."

The agent never runs `dandori accept` for you. It shows the approval details, revision, lock digest, and reviewer advice, then hands you the terminal command:

```sh
dandori accept ID --person alex --revision REV
```

Read the advice, run that command yourself in a terminal, and type the confirmation.

## 5. Break down, work, check CI, and stop for the day

1. Ask **"What's next?"** On an accepted empty plan, the agent proposes breaking the plan into epics, stories, and tasks. Approve the breakdown before work starts.
2. Say **"Work on the next ready task."** The agent picks the next ready task, implements it, runs targeted tests, and reports what changed.
3. Ask **"Check CI."** The agent reports whether Windows, macOS, and Linux passed on the reviewed commit. Decide whether to finish the story or ask the agent to fix a failure.
4. When you stop for the day, tell the agent to commit work in progress or finish the current task. Your next session will pick up from the saved records.

## 6. Remove setup

When you want to remove Dandori's managed files from the project, say:

> "Preview removing Dandori setup here."

The agent shows which skill files, `AGENTS.md` block, local Claude hook, and `.dandori-setup.json` receipt Dandori will remove, while leaving your own files and saved account name untouched. Review the preview and tell the agent to run the uninstall.

## Automated CLI exercise

To try the low-level CLI commands directly with [label.md](examples/label.md), run `python docs/examples/walkthrough.py` with Python 3.10 or later from the Dandori source checkout. It uses disposable projects to exercise plan creation, stale edits, skill setup, and custom workflows.

Next: [Everyday use](usage.md) · [For agents](for-agents.md) · [Command reference](commands.md)
