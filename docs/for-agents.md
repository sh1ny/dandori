# For agents

[Docs](index.md)

Start every session in a Dandori project by running `dandori prime` or `dandori prime --json`. The briefing returns the active rules, the resolved person name and its source, restricted person-only actions, and every live item with its next command and step skill.

Use `dandori next` to select the next ready task, `dandori show ID` to inspect acceptance criteria and design blocks, `dandori create` to draft records, and `dandori review ID --json` or `dandori code-review ID --json` when acting as an independent reviewer. Pass `--person` and your own `--agent` on every delegated write, and hand owner-only terminal commands to the person.

Do not copy or hardcode workflow rules. Read them from these sources:

- `dandori prime` gives the live briefing derived from the active workflow.
- [The shipped `dandori` entry skill](../lib/workflows/skills/dandori/SKILL.md) defines the entry routing installed by `dandori setup`.
- [Command reference](commands.md) lists host flags, read commands, write options, and exit codes.
