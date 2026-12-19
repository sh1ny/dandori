---
format: 2
id: "t-dfba9d3d03c35c8a696b6732673b0b8e"
kind: "task"
status: "done"
summary: "Publish generated tasks root first and recover interrupted releases"
parent: "s-0b556c8c1c5a7281969ec851832bd06a"
depends: ["t-9e2ab5e8acdfc93f4023fb79cad9e7d9"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#promotion"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:43Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:33:07Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:42:49Z","reason":"Implemented root-first change task release, task-v3, bullet-order sorting and interrupted release recovery in 9d9d3de; CI green at https://github.com/sh1ny/dandori/actions/runs/50530944023"}
complexity: "complex"
seal: {"metadata":"706a726fef1041c043d3b842db39e1519008e8ca4ae1d9147984973d2c9c353c","structure":"9c222a096fd86d31ceef0bf84c955e440daad0b8921f53f3cdabb67b1ceb74fe","Triage":"86b15337d38496f421fe863a849e61f468c6e8b99450ff8e1b936396bf1b2315","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"01d763a58c02a4b2078bf5361f82baf25ea64888c71ba6f0fcab2e5c47d78b0a","Acceptance":"a60931411caef399e695eb6f1bcaa895e87fab94df10d4c169f2fcd0c59d9579","Notes":"79b2d71ec0c0b15af47d1070d4350b4696f6888fa1570f44c9d31c0a1a416e83"}
---
# Publish generated tasks root first and recover interrupted releases

## Triage

components: yes | lib/src/store.dart:912 | Store publication coordinates graph and review.
state: yes | lib/src/store.dart:912 | Sealed release controls generated tasks.
concurrency: yes | lib/src/store.dart:912 | Crash can split publication.
boundary: yes | lib/src/store.dart:912 | Root receipt must travel across checkouts.
volume: no | lib/src/store.dart:912 | At most three default children.
harm: yes | lib/src/store.dart:912 | Never overwrite other work.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Implement low pass and higher accept release. Derive tasks, order and links from locked bullets. Use a workflow-declared generated-child edit rule or format, never a parent-kind check. Owner condition 2.1 supersedes child-first staging: commit root first with sealed child IDs, digests and reconstruction inputs; no private journal.

## Acceptance

- Reject self-review, blockers, stale or agent acceptance and later generated scope edits. Preserve ordinary task edits. No manual additions or cross-root references.
- Publish no child before the root. Missing tasks yield release pending on reads without writes. The next write restores exactly the missing IDs from the root, never overwriting a conflict or duplicating completed work. Check recovery in a fresh store.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_release_test.dart, test/planning_recovery_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
