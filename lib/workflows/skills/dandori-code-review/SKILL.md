---
name: dandori-code-review
description: Collect independent reviewer reports and commit one code review round.
---
Coordinate one complete review round for the submitted story or change candidate.

1. Run `dandori code-review <id>` to inspect the selected reviewer roles, risk rank, and reasons.
2. Fetch each role's packet with `dandori code-review <id> --reviewer <role>`, including the locked-test manifest (or empty-manifest reason), any approved test correction diffs, and pinned policy sources.
3. Exclude the submitting implementer and actors who finished completed child tasks from reviewing their own work. Have independent actors compare caller behavior and tests against the agreed module design and any review supplement.
4. Combine all reports in one JSON payload and submit `pass-code` when no blocking findings remain and all declared pending markers are removed, or `request-code` otherwise. Keep owner-only actions (`accept`, `approve-test`, `reassign-code`, `authorize-code`, `drop`) explicit.
