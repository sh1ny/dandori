# For agents

[Docs](index.md)

Start every session in a Dandori project by running `dandori prime` (or `dandori prime --json`). It returns the active rules, the resolved person name and its source, restricted person-only actions, and all live work with the next command and step skill for each item.

Do not copy or hardcode workflow rules. Read them from:

- `dandori prime` (live briefing derived from the active workflow)
- [The shipped `dandori` entry skill](../lib/workflows/skills/dandori/SKILL.md) (installed by `dandori setup`)
- [Command reference](commands.md) (host flags, read commands, write options, and exit codes)
