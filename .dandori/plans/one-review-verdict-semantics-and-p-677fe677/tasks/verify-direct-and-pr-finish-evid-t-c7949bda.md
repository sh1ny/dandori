---
format: 2
id: "t-c7949bdacab8097feed094f32260969e"
kind: "task"
status: "done"
summary: "Verify direct and PR finish evidence against the passed tree"
parent: "s-6e955a3698db440557b2f34e31a87a71"
depends: ["t-e4905d154961788cadf85aea13b2bfd5"]
design: ["p-677fe677b6d6b14a3ef26401c343ea39#context","p-677fe677b6d6b14a3ef26401c343ea39#decisions","p-677fe677b6d6b14a3ef26401c343ea39#interactions","p-677fe677b6d6b14a3ef26401c343ea39#state","p-677fe677b6d6b14a3ef26401c343ea39#limits","p-677fe677b6d6b14a3ef26401c343ea39#verification","p-677fe677b6d6b14a3ef26401c343ea39#modules","p-677fe677b6d6b14a3ef26401c343ea39#evidence","p-677fe677b6d6b14a3ef26401c343ea39#review-scope"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:58:33Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:05:13Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:14:50Z","reason":"Implemented finishEvidence and verifyExactCheckout in comparison_scope.dart, routed prepareCodeReviewFinishAsync and prepareCodeReviewAcceptanceAsync through them, and folded in Opus's suggestions. semantics_finish_test.dart, semantics_citations_test.dart, and ad90e01 corpus passed locally; CI run 50623268430 passed on Windows, Ubuntu, and macOS."}
complexity: "complex"
seal: {"metadata":"48756616a50511ec9bc7e9a2c2d4c302cb05e97eb79975f8d5460148377b0155","structure":"f742b19fc89ddfadd045e1de46e1e41cd8445d9c54bae5a860b4184fa92e8001","Triage":"855c2a65289c5cfef54e91e61ca75309c8cef1880038aec9f97720660ead04a1","Design detail":"66c6a9d846bf801c04114f3cde348ffc2b37bb918294086a74269d572e09b658","Work":"63f1fdc8058395ee522aeb7afa3fca3923b4c3d70cc89b2ddcf3c44516d34e99","Acceptance":"e1b03519400a77bfa9d553be0d3226fae5d37e5c04b6fd8f6cfe66416931e5ef","Notes":"0819930d58f4c5bbc626bb8a8be5bee377077254b346f9283bdd0bb7a077c4ea"}
---
# Verify direct and PR finish evidence against the passed tree

## Triage

components: yes | lib/src/code_review.dart:3053 | Finish and acceptance ask different questions
state: yes | lib/src/code_review.dart:3053 | Proof binds a pass
concurrency: yes | lib/src/code_review.dart:3053 | Fence ancestry reads
boundary: yes | lib/src/code_review.dart:3053 | CI supplies checkout evidence
volume: yes | lib/src/code_review.dart:3053 | Reuse reviewed digests
harm: yes | lib/src/code_review.dart:3053 | Wrong merge can ship

## Design detail

context: p-677fe677b6d6b14a3ef26401c343ea39#context
decisions: p-677fe677b6d6b14a3ef26401c343ea39#decisions
interactions: p-677fe677b6d6b14a3ef26401c343ea39#interactions
state: p-677fe677b6d6b14a3ef26401c343ea39#state
limits: p-677fe677b6d6b14a3ef26401c343ea39#limits
verification: p-677fe677b6d6b14a3ef26401c343ea39#verification

## Work

Use the comparison module for finish proof facts and exact pending code acceptance HEAD. Preserve direct and PR receipt shapes, diagnostics and candidate/tested lock checks. The post-confirmation HEAD fence at engine.dart:3617 stays in guarded commit. Do not relax checkout mismatch.

## Acceptance

- Current checkout and direct tested SHA independently descend from or equal the pass with matching filtered trees. Require a distinct matching merge with PR head second and a matching descended PR head.
- Reject HEAD movement, wrong ancestry, mode or workflow changes and unreadable trees. Store-only differences permit tree equality but not exact code acceptance. Replay proofs offline.

## Notes

Planner suite: test/semantics_finish_test.dart. Keep existing coverage running. Do not edit the locked suite or engine.dart and store.dart; escalate a wrong test to the planner and owner.
