---
name: dandori-plan-review
description: Review a submitted dandori plan or change and record a structured verdict.
---
Review the submitted proposal packet independently. Never review your own proposal.

1. Read the review packet with `dandori review <id>`, including the pinned acceptance minimum, ordered policy sources, cited code, and risk bar.
2. Check the proposed module design: verify a caller can use and test each interface and that decisions stay behind real seams rather than duplicating across callers. Cite a concrete failure under the existing finding rules; absence of a particular phrase is not a blocker.
3. For a promoted plan, check that `Design` records the dropped source change ID, original comparison base, test locks, raises, and unresolved findings.
4. Record every blocking or advisory finding with a class, severity, likelihood, concrete trigger, observable effect, and valid unit citation. On later rounds, decide every open blocker as `open`, `resolved`, or `advice` with a reason.
5. Submit `pass` only when no blocking findings or blocking open questions remain; otherwise submit `request`. Low changes below the acceptance minimum release directly on `pass`; higher-risk changes and plans wait for owner `accept` at an approved channel.
