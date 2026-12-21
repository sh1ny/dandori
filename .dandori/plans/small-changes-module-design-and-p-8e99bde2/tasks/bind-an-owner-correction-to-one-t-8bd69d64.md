---
format: 2
id: "t-8bd69d6407c4e49fe8bb0e738c086328"
kind: "task"
status: "done"
summary: "Bind an owner correction to one path and digest"
parent: "s-0ce49e14bac99b737f6606538c28bd74"
depends: ["t-72eab758d2cdd2ee06ffb4c25be55568"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#exceptions","p-8e99bde27b999c3601b6ac8830c1bb81#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:31Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T18:51:23Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:03:29Z","reason":"Implemented owner-approved test replacement grants in 658ab82 and ce8c03e; CI green at https://github.com/sh1ny/dandori/actions/runs/50527029232"}
complexity: "complex"
seal: {"metadata":"b271bc4beaa12eee667717ee7e514ebd7d875d61383bed27bde2bcb552b728b7","structure":"152c29f2a417f30a76b24bc03d3d80e981a8c4b9d024c1985aebf7f57e7f8e63","Triage":"e5fab5df03521be4bc3254f2c10622a4f4d5dd4171d9adc34a4c7c6bc4aad61f","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"0f4c9c8fafbeb16a6201c6ab935fae27efc409961e426d6616c41d705e487480","Acceptance":"337a938bcb5c4c028219554575f809401305230a38e48121ff67caf416a415cc","Notes":"63fb18207eeea2e3ae552cfb964997c76c452c310ab33a8c8d8fe69663f17717"}
---
# Bind an owner correction to one path and digest

## Triage

components: yes | lib/src/engine.dart | Approval, comparison and packet modules share a subject.
state: yes | lib/src/engine.dart | Persist grant chain.
concurrency: yes | lib/src/engine.dart | An owner answer can arrive late.
boundary: yes | lib/src/engine.dart | Approval subject crosses process boundaries.
volume: yes | lib/src/engine.dart | Correction diffs need bounds.
harm: yes | lib/src/engine.dart | Wrong decisions could authorize changed tests.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Implement approve-test through terminal and configured channel subjects. Chain exact grants from the original expectation, preserve untouched paths and show citable correction diffs and reasons even outside the review range.

## Acceptance

- Reject wrong owners, agents, stale snapshots, foreign or mismatched subjects, missing blobs and unapproved edits. No prompts on preview. No grant in review or reviewed; withdraw or revise first.
- A replacement may keep the declared pending marker at the same line. Compute its new deletion digest and require removal by pass. Verify the grant chain offline. An approval never counts as a pass.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_grant_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
