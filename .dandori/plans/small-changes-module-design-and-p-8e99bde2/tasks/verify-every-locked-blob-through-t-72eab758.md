---
format: 2
id: "t-72eab758d2cdd2ee06ffb4c25be55568"
kind: "task"
status: "done"
summary: "Verify every locked blob through story finish"
parent: "s-0712ae466c2e3c12678bc0dd6036ab8a"
depends: ["t-72171aaa34b705cf1dde8f15e38ce067"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:27Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T18:41:52Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T18:49:49Z","reason":"Implemented locked-test verification at submit-code, pass-code and finish, offline proof replay, packet visibility and story-v3 default in 6999d82; CI green at https://github.com/sh1ny/dandori/actions/runs/50525691304"}
complexity: "complex"
seal: {"metadata":"693d12da44601df74a6fe0c2a7ce1b32e95786bd4876f40d48dfa988bf8d2d8c","structure":"3e224a5ff113f46d8b7b9541629dbf47d16ecc134e67b62b75558826b8e9b8bc","Triage":"695cbdad18ec1576faff4e6e570f99c7f63cf9f378ad87be1a4faf9a0637343b","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"df4894f5ac4438d178729da64372fcf3f15ce43475c92989ece7a80a5cbc082b","Acceptance":"0a9bb00dda4f7ebcd176de3a90aa77c1ba8de6c12da9691c6eb5653aab6355fd","Notes":"55a746d311817ac048c73b65c204705c88aa1b7072bca2adcc6056608b1ad792"}
---
# Verify every locked blob through story finish

## Triage

components: yes | lib/src/code_review.dart | Compare review and CI trees through the Git seam.
state: yes | lib/src/code_review.dart | Persist comparison receipts.
concurrency: yes | lib/src/code_review.dart | HEAD can move before verdict.
boundary: yes | lib/src/code_review.dart | Review evidence changes.
volume: yes | lib/src/code_review.dart | Avoid repeated blob reads.
harm: yes | lib/src/code_review.dart | Unapproved tests could ship.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Compare by exact path, regular mode and digest without requiring lock ancestry. Bind proof to submission, verdict and tested tree. Select story-v3 by default. Keep the existing story-v2 regression cases explicitly on that format, including review_cutover_test; do not weaken their behavior.

## Acceptance

- Rebase and extra files pass. Changes to helpers, mode, case, content or newlines fail. A declared tag may be removed alone without owner action; it must be gone by pass.
- Use raw Git Windows fixtures. Reject stale or altered receipts offline. Existing stories close without fabricated locks. Check the real store separately.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_gate_test.dart, test/planning_git_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
