---
name: dandori-code-review
description: Collect independent reviewer reports and commit one code review round.
---
Coordinate one complete review round for the submitted story or change candidate.

1. Run `dandori code-review <id>` to inspect the selected reviewer roles, risk rank, and reasons.
2. Fetch each role's packet with `dandori code-review <id> --reviewer <role>`, including the locked-test manifest (or empty-manifest reason), any approved test correction diffs, retired suites, and pinned policy sources.
3. Exclude the submitting implementer and actors who finished completed child tasks from reviewing their own work. Have independent actors compare caller behavior and tests against the agreed module design and any review supplement.
4. Combine all reports in one JSON envelope passed via `--text-file` and submit `pass-code` when no blocking findings remain and all declared pending markers are removed, or `request-code` otherwise. Keep owner-only actions (`accept`, `approve-test`, `reassign-code`, `authorize-code`, `drop`) explicit.

## Verdict JSON envelope

Shipped runnable examples live beside this skill:

- [pass-code.json](pass-code.json) — clean passing verdict with empty `findings` and `decisions`
- [request-code.json](request-code.json) — blocking verdict with one concrete finding

The top-level object carries `id`, `revision` (current record revision), `submit` (1-based `submit-code` history event position), `round` (verdict round number), `candidate` (full 40- or 64-hex commit SHA), and `reports` (exactly one report per selected reviewer role). Each entry in `reports` repeats those five identity fields unchanged alongside `reviewer`, `person`, `agent`, `findings`, and `decisions` (using empty arrays when none apply).
