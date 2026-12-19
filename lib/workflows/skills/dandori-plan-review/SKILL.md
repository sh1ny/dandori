---
name: dandori-plan-review
description: Review a submitted dandori plan and record a structured verdict.
---
Review the submitted plan packet independently. Never review your own proposal.

1. Read the review packet with `dandori review <id>` and inspect the cited code and risk bar.
2. Record every blocking or advisory finding with a class, severity, likelihood, concrete trigger, observable effect, and valid unit citation.
3. On later rounds, decide every open blocker from the previous round as `open`, `resolved`, or `advice` with a reason.
4. Submit `pass` only when no blocking findings or blocking open questions remain; otherwise submit `request`.
5. Wait for the owner to accept a passing plan at an approved channel.
