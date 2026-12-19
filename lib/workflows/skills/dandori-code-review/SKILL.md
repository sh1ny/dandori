---
name: dandori-code-review
description: Collect independent reviewer reports and commit one story review round.
---
Coordinate one complete review round for the submitted story candidate.

1. Run `dandori code-review <story-id>` to see the required reviewer roles and reasons.
2. Fetch each role's packet with `dandori code-review <story-id> --reviewer <role>` and have independent actors produce one report per selected role.
3. Exclude the submitting implementer and actors who finished completed child tasks from reviewing their own work.
4. Combine all reports in one JSON payload and submit `pass-code` when no blocking findings remain, or `request-code` otherwise.
