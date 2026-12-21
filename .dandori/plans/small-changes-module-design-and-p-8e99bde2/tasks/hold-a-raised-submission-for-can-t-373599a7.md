---
format: 2
id: "t-373599a7565492405dd0ef22365e9911"
kind: "task"
status: "done"
summary: "Hold a raised submission for candidate-bound acceptance"
parent: "s-6fb94ca235d43e164c5b2584ddd05b11"
depends: ["t-8604cabe0cecaf6a7992020bd1a3f797"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#tests","p-8e99bde27b999c3601b6ac8830c1bb81#exceptions"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:50Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:56:30Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T20:21:45Z","reason":"Implemented candidate-bound awaiting-code-acceptance and locked-path size exclusion; CI green (runs 50533656396, 50534249615)."}
complexity: "complex"
seal: {"metadata":"3dc6c6e1a5b4ef6bab90b2411e08688a4b2f7054887e8c64a10887d562882b64","structure":"9b3b45bc57bb6adafd8e0b8de4b40e37e39d02f8b8c36fbd453679954f3d299a","Triage":"8a33c8648c0a7749fbf26c6d4179796f93a2b630614817332bdc4e45570002c9","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"05eb5bb8b54b3198ea701a75651de29c6514bd1774c77e0329021b74c0931cf6","Acceptance":"a05200494bf765a9de78beca156fed383de6505694d5570d070a3daafeab6975","Notes":"b2f6cd494135fde6256c3829b9e378ca48f7a415fb61ff59d1e1642bf7056efd"}
---
# Hold a raised submission for candidate-bound acceptance

## Triage

components: yes | lib/src/code_review.dart:571 | Compare, route and request owner consent.
state: yes | lib/src/code_review.dart:571 | Retain raises and acceptance debt.
concurrency: yes | lib/src/code_review.dart:571 | Recheck pending submission after prompt.
boundary: yes | lib/src/code_review.dart:571 | New protected subject and counts.
volume: yes | lib/src/code_review.dart:571 | Cumulative line counts grow.
harm: yes | lib/src/code_review.dart:571 | A stale grant could release other work.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Add workflow-routed awaiting-code-acceptance, activated only for an unaccepted proposal crossing its pinned minimum. Count verified locked paths outside size rules only, keep them in diff and other signals. Record raw and counted totals.

## Acceptance

- Enforce 99/100 and 399/400 thresholds, sensitive hits and supplements. Withhold review until approval; withdraw before approve-test in awaiting-code-acceptance. Keep debt on withdrawal and retry.
- Bind the current submission and generated identities to the late owner answer. Reject moved HEAD and replay substitution. Already accepted work gains roles without a second acceptance.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_raise_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
