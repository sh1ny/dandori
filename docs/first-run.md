# First run

[Docs](index.md)

This walkthrough takes you from an unconfigured project to an accepted plan, finished task, and clean uninstall. Make sure `dandori` is on your `PATH` ([Install Dandori](install.md)).

## 1. Bootstrap before any skill exists

Open your agent in a project directory and say:

> "Run `dandori prime` and set up Dandori here."

The agent runs `dandori prime` (which reads without creating `.dandori/`), sees that no name is saved (`personSource: ask`), and previews setup with `dandori setup --agent <target> --dry-run`.

You see the skill roots, the `AGENTS.md` block, and any local files (`.dandori-setup.json`, plus `.claude/settings.local.json` for Claude Code). Confirm your name (`dandori setup --default-person alex`) and approve running setup.

## 2. Plan a feature or make a quick change

Say:

> "Plan replacing the ambiguous export button label." (Or for a small, self-contained fix: "Create a quick change for X.")

The agent drafts the plan using `dandori create --root . --kind plan ...` (or `--kind change`) and prints the new ID, status (`draft`), and summary. Read the draft and tell the agent to adjust anything that does not match your intent.

## 3. Ask what's next and request independent review

Start a fresh session or ask:

> "What's next?"

The agent runs `dandori prime` and reports that the draft plan is ready to submit for review. Tell it:

> "Submit the plan and have an independent reviewer review it."

An independent reviewer (never the author) runs `dandori review ID --json`, checks the proposal, and records either `request` (with blocking findings) or `pass` (with optional advice).

## 4. Inspect advice and accept at a terminal

When the plan is `passed`, ask what's next or say:

> "I accept."

The agent does not run `dandori accept` for you. Instead, it runs `dandori approval-request ID` so you can read the exact revision, lock digest, and reviewer advice, and hands you the terminal command:

```sh
dandori accept ID --person alex --revision REV
```

Run that command yourself in a terminal and type the confirmation.

## 5. Break down, work, interpret CI, and stop for the day

1. Ask **"What's next?"** On an accepted empty plan, `dandori prime` points to breakdown (`dandori create` for epics, stories, and tasks).
2. Ask **"Work on the next ready task."** The agent picks the next ready task with `dandori next`, starts it, implements the change, runs targeted tests, pushes, and waits for CI.
3. Interpret CI: verify every required platform job is green on the reviewed commit before finishing a story.
4. To stop for the day, commit work in progress or finish the current task; `dandori prime` will orient your next session from the saved records.

## Automated CLI exercise

To try the low-level CLI commands directly with [label.md](examples/label.md), run `python docs/examples/walkthrough.py` (Python 3.10+) from the Dandori source checkout. It uses disposable projects to exercise plan creation, stale edits, skill setup, and custom workflows.

Next: [Everyday use](usage.md) · [For agents](for-agents.md) · [Command reference](commands.md)
