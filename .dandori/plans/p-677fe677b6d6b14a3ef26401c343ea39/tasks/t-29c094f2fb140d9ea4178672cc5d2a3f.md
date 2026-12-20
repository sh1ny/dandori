---
format: 2
id: "t-29c094f2fb140d9ea4178672cc5d2a3f"
kind: "task"
status: "done"
summary: "Switch live and offline checks together and prove compatibility"
parent: "s-a3bacff972637dac052882cb4b22ba7b"
depends: ["t-01c1f8afbcab20074de107a4e30be882","t-08c70a77f3a2e37cc82de394fb310b48"]
design: ["p-677fe677b6d6b14a3ef26401c343ea39#context","p-677fe677b6d6b14a3ef26401c343ea39#decisions","p-677fe677b6d6b14a3ef26401c343ea39#interactions","p-677fe677b6d6b14a3ef26401c343ea39#state","p-677fe677b6d6b14a3ef26401c343ea39#limits","p-677fe677b6d6b14a3ef26401c343ea39#verification","p-677fe677b6d6b14a3ef26401c343ea39#modules","p-677fe677b6d6b14a3ef26401c343ea39#review-scope","p-677fe677b6d6b14a3ef26401c343ea39#evidence"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:58:38Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:37:40Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:41:43Z","reason":"Unified prepareCodeReviewVerdictAsync and replayCodeReviewVerdict through applyCodeReviewVerdict with strict offline validation and atomic state installation. semantics_replay_test.dart passed locally, old vs new read-only store comparison matched identically across 134 items (11 reviewed items, 13 verdicts), and CI run 50626157152 passed on Ubuntu, macOS, and Windows."}
complexity: "complex"
seal: {"metadata":"5b3662714345f2d10d2c39e554a5c38c7242360833e6d15aea551577500b3fad","structure":"aa1201b28e91d3bbe18e508639383ed7448b9130e5b7e2692d0be79d1583e9c7","Triage":"ea9f43726cec50c1e78379479cc27d89e0cfdf7f0df287b02a0651c4da5342c5","Design detail":"66c6a9d846bf801c04114f3cde348ffc2b37bb918294086a74269d572e09b658","Work":"fdaea12196e79a39b3f573913d10185cd795eb5fee0f0a0bcf697b844f0a12ee","Acceptance":"0c28fbe21fc9dd617e29650be2271f2a8958db66732bf906c7e0faaf3dab094d","Notes":"c20c6133a51eab436fba166c4c65f1545a1f8116e859583511c4a89dbcf62fb5"}
---
# Switch live and offline checks together and prove compatibility

## Triage

components: yes | lib/src/code_review.dart:2471 | Codec and commands must agree
state: yes | lib/src/code_review.dart:2471 | Sealed history spans rounds
concurrency: no | lib/src/code_review.dart:2471 | No Git during replay
boundary: yes | lib/src/code_review.dart:2471 | Wire and stored shapes differ
volume: yes | lib/src/code_review.dart:2471 | Cover every existing verdict prefix
harm: yes | lib/src/code_review.dart:2471 | Changed replay can strand a store

## Design detail

context: p-677fe677b6d6b14a3ef26401c343ea39#context
decisions: p-677fe677b6d6b14a3ef26401c343ea39#decisions
interactions: p-677fe677b6d6b14a3ef26401c343ea39#interactions
state: p-677fe677b6d6b14a3ef26401c343ea39#state
limits: p-677fe677b6d6b14a3ef26401c343ea39#limits
verification: p-677fe677b6d6b14a3ef26401c343ea39#verification

## Work

Normalize live and stored shapes separately and use the shared fold in both. Install only after proof and all validation. Remove permissive loops. Compare frozen LF fixtures and independently run old and new readers read-only on the same current dandori .dandori snapshot and any owner-identified stores. Report revisions, counts and differences outside tests.

## Acceptance

- Require correct event identity, pins, canonical IDs, citation shape and boolean scope. Refuse malformed synthetic inputs with located diagnostics, no partial updates or duplicate Notes. Stories and changes round-trip with the same packet, routing and proof.
- All eleven ad90e01 verdicts and every valid current-store result must match at each prefix and final state. Any difference stops cutover for correction or separate owner-approved compatibility work. Intentional refusals only on synthetic invalid fixtures.

## Notes

Planner suite: test/semantics_replay_test.dart. Keep existing coverage running. Do not edit the locked suite or engine.dart and store.dart; escalate a wrong test to the planner and owner.
