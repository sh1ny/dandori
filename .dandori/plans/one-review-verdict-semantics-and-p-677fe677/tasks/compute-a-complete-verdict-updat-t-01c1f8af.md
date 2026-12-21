---
format: 2
id: "t-01c1f8afbcab20074de107a4e30be882"
kind: "task"
status: "done"
summary: "Compute a complete verdict update without mutating prior state"
parent: "s-a3bacff972637dac052882cb4b22ba7b"
depends: []
design: ["p-677fe677b6d6b14a3ef26401c343ea39#context","p-677fe677b6d6b14a3ef26401c343ea39#decisions","p-677fe677b6d6b14a3ef26401c343ea39#interactions","p-677fe677b6d6b14a3ef26401c343ea39#state","p-677fe677b6d6b14a3ef26401c343ea39#limits","p-677fe677b6d6b14a3ef26401c343ea39#verification","p-677fe677b6d6b14a3ef26401c343ea39#modules","p-677fe677b6d6b14a3ef26401c343ea39#review-scope","p-677fe677b6d6b14a3ef26401c343ea39#evidence"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:58:36Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:27:15Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:37:37Z","reason":"Implemented CodeReviewReplayState.copy() and pure applyCodeReviewVerdict in lib/src/code_review.dart. semantics_fold_test.dart and ad90e01 corpus passed locally; CI run 50625730100 passed on Ubuntu, macOS, and Windows."}
complexity: "complex"
seal: {"metadata":"e73a2c7eed21601868bc011c0152aa3834ccb66962697af526059725602f8e08","structure":"d43edcf6171c797d26a64c5b6f1cd159b41fc013ee984533d0930458ae38066a","Triage":"b38843ceb5f86237f09b34825c976238cf443af62cd06f14404d36c0cd5b2672","Design detail":"66c6a9d846bf801c04114f3cde348ffc2b37bb918294086a74269d572e09b658","Work":"eac360bb7f478e00029ae72d91575309e1df14164b14ce977cb65916728a3f99","Acceptance":"846d2d299b12484170d4d737c48d95da8491b4c68dbd93830fb5d91822035a1f","Notes":"d53cd5eeba2ee0688fbed085ef919bf9d896f8d120aff853ee676f9dea0d63df"}
---
# Compute a complete verdict update without mutating prior state

## Triage

components: yes | lib/src/code_review.dart:2266 | One rule feeds two consumers
state: yes | lib/src/code_review.dart:2266 | Blockers carry over
concurrency: no | lib/src/code_review.dart:2266 | No external reads
boundary: yes | lib/src/code_review.dart:2266 | Role decisions are untrusted
volume: yes | lib/src/code_review.dart:2266 | Index decisions once
harm: yes | lib/src/code_review.dart:2266 | Passing with a blocker invalidates review

## Design detail

context: p-677fe677b6d6b14a3ef26401c343ea39#context
decisions: p-677fe677b6d6b14a3ef26401c343ea39#decisions
interactions: p-677fe677b6d6b14a3ef26401c343ea39#interactions
state: p-677fe677b6d6b14a3ef26401c343ea39#state
limits: p-677fe677b6d6b14a3ef26401c343ea39#limits
verification: p-677fe677b6d6b14a3ef26401c343ea39#verification

## Work

Implement pure applyCodeReviewVerdict behind code review. Take normalized role facts, prior state and event context. Validate roster, actors, IDs and decision ownership once. Return diagnostics or ordered reports, advice and the proposed blocker, batch and pass update. Use the existing blocking predicate.

## Acceptance

- Reject excluded actors, missing lead, wrong roster, missing, foreign, duplicate, new and closed decisions. Preserve prior order and append new blockers. Track open, resolved and advice separately.
- Require pass iff zero blockers across roles. Preserve roster order, escaped input-order advice, batch release and pass evidence. No mutation on success or failure.

## Notes

Planner suite: test/semantics_fold_test.dart. Keep existing coverage running. Do not edit the locked suite or engine.dart and store.dart; escalate a wrong test to the planner and owner.
