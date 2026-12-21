---
format: 2
id: "t-8604cabe0cecaf6a7992020bd1a3f797"
kind: "task"
status: "done"
summary: "Run the reviewed story cycle on a change root"
parent: "s-6fb94ca235d43e164c5b2584ddd05b11"
depends: ["t-dfba9d3d03c35c8a696b6732673b0b8e","t-8bd69d6407c4e49fe8bb0e738c086328"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#tests","p-8e99bde27b999c3601b6ac8830c1bb81#exceptions","p-8e99bde27b999c3601b6ac8830c1bb81#promotion"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:48Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:44:37Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:56:27Z","reason":"Wired change-v1 combined code review with test-lock enforcement and verified CI green (run 50532335405)."}
complexity: "complex"
seal: {"metadata":"5c63083b86918c86e9402439b9b600897eba6a9c8e329b3e6aac53df7b0c12c8","structure":"7fd7ba33649375bc3f1e482141b18bc8afc6f45ad564ec7ed4e3c9ce5900b24e","Triage":"d504581a1c3ec24b7826334f10172cc2490db9b216730ebdadca1b6731b0a46d","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"7780bfe2eb64bf86130fa0e33299377c681ef684fd9a17200019f9203ef11b30","Acceptance":"b061eac49c005729e94bf8832e8a07c9d228bed4543ca5c9368b85a400b12778","Notes":"ae0898e5d221b02b2339b54b6dbd24bf8f41634e386ad2a11843ba6add0c0b5f"}
---
# Run the reviewed story cycle on a change root

## Triage

components: yes | lib/src/code_review.dart:620 | Shared packet, roles and CI logic.
state: yes | lib/src/code_review.dart:620 | Separate proposal and code histories.
concurrency: yes | lib/src/code_review.dart:620 | Candidate changes during review.
boundary: yes | lib/src/code_review.dart:620 | Packet and finish evidence are public.
volume: yes | lib/src/code_review.dart:620 | Cumulative review can grow.
harm: yes | lib/src/code_review.dart:620 | Self-approval defeats review.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Bind test locks, proposal and code contexts, separate histories, reviewer rules, handoff and CI closure by purpose. Apply the same locks and replacement approval rules on changes.

## Acceptance

- Require a done task and no live tasks. Keep generated order and floor through drops. Reject self-review, stale reports, unapproved file drift and wrong CI. Preserve open blockers and proposal locks across handoff.
- Show actual steps in plain and JSON output. Keep advice and verdict identities separate. A promoted change can drop with successor ID but cannot convey a pass.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_review_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
