---
format: 2
id: "t-1aab029b974798aee618e5d8fda0a1a8"
kind: "task"
status: "dropped"
summary: "Ship module design and change handoff skills"
parent: "s-b9882a374b45ef70d75e9c6be782c3bf"
depends: ["t-373599a7565492405dd0ef22365e9911"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#modules","p-8e99bde27b999c3601b6ac8830c1bb81#promotion"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:55Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T18:16:24Z","reason":"Recreated by the planner with corrected dependencies after Opus breakdown review round 1 (skills now depend on the review task; cutover joins skills and raise). Dropped by Ormy for the owner."}
complexity: "involved"
seal: {"metadata":"e85ef9681a867877ceb5094175f59fa68661747c7237381414ac74729a075061","structure":"0f951d32502e32d98a27859809a870e166e09b3f4b495ce62a44f295ec0895f7","Triage":"a61f412b524bae4f0eb01060aacc1dd7aab5e5a1208efbb6a4e226f6c86aee12","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"801e1a9bba14dbf891d5ad92345221925b133c58dd480976e9c1c2103adab2b1","Acceptance":"0d26c8e456a7b725f338d84b3121aa4aa925f640aa10024e40b51a97ba34ece0","Notes":"3a959b7157e102f4d5dfd7ef67ec70db85e664764301e62d11a23d3f61264b34"}
---
# Ship module design and change handoff skills

## Triage

components: yes | lib/workflows/default.yaml:50 | Multiple step and reviewer skills share the contract.
state: no | lib/workflows/default.yaml:50 | No new record state.
concurrency: no | lib/workflows/default.yaml:50 | Reuse setup publication.
boundary: yes | lib/workflows/default.yaml:50 | New resource pins are a workflow contract.
volume: no | lib/workflows/default.yaml:50 | Fixed set of resources.
harm: no | lib/workflows/default.yaml:50 | No new authority.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Update the eight skills in the plan with new versions, hashes and bindings. Explain caller contracts, hidden decisions, real seams and observable tests before coding. Show a complete short low-risk change with one-line answers in dandori-plan. Describe linked promotion, file locks, withdrawals, corrections and CI.

## Acceptance

- Inspect the low example and promotion steps manually. No model evaluation or prose assertions. CI verifies shipped and installed bytes, stale pins, show, next and reviewer skill identity.
- Give actionable short and full design guidance at planning, review, breakdown, task work and code review. Keep owner-only actions explicit.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_skills_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
