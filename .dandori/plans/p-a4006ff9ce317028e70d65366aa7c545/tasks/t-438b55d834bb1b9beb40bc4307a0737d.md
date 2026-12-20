---
format: 2
id: "t-438b55d834bb1b9beb40bc4307a0737d"
kind: "task"
status: "done"
summary: "Prove safe handoff with a nontransactional writer"
parent: "s-d4193edf9e7e9cb9f875dd49327079e9"
depends: ["t-39313324cb34e671c3bd3fbecb326e50"]
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules","p-a4006ff9ce317028e70d65366aa7c545#stores"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:13:39Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:09:05Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:33:57Z","reason":"Verified all five tests in test/guard_writer_session_test.dart pass against the guarded commit implementation and reusable Writer contract in test/support/guard.dart, with zero analyzer issues."}
complexity: "complex"
seal: {"metadata":"a7ff58e3b12ce7482a6549434f64b3d578c2a7089e08e406b9700fdd364165b6","structure":"ac63fccfcb412f6cd428066a87e5b9e49108185304dd13db1f3cef80c2dfcd62","Triage":"d368212bd8e7e71ed0ffce995e3a3a4d60c67b66723fa071e097a641ed977ceb","Design detail":"722db0871ac8269ad1b06d471ff4636f6e99e54cb02ebe6795094d4c89173d70","Work":"d6db2b4a64ad0dcfe569d7c3d0e83cf3c97a40288b11cdd97b3c3c91e6914cca","Acceptance":"e71063da5365e07698561ea9e9e34b0185f7ffb99a68474eace114beaa55bf79","Notes":"a40f6f6141c5f0a3081c5b8de4b4d789718c2ea0f6b1a3e792458cdda866ff04"}
---
# Prove safe handoff with a nontransactional writer

## Triage

components: yes | new:test/guard_writer_session_test.dart | Writer implements the Store seam.
state: yes | new:test/guard_writer_session_test.dart | Sessions retire after publication.
concurrency: yes | new:test/guard_writer_session_test.dart | A late holder must not publish.
boundary: yes | new:test/guard_writer_session_test.dart | Backend replies can be lost.
volume: no | new:test/guard_writer_session_test.dart | Use two sessions and one release.
harm: yes | new:test/guard_writer_session_test.dart | An unfenced holder can overwrite the winner.

## Design detail

context: p-a4006ff9ce317028e70d65366aa7c545#context
decisions: p-a4006ff9ce317028e70d65366aa7c545#decisions
interactions: p-a4006ff9ce317028e70d65366aa7c545#interactions
state: p-a4006ff9ce317028e70d65366aa7c545#state
limits: p-a4006ff9ce317028e70d65366aa7c545#limits
verification: p-a4006ff9ce317028e70d65366aa7c545#verification

## Work

Exercise the real guard on a reusable test-only memory writer contract. Keep session details inside the adapter. Do not ship a remote service, queue or vendor calls. Carry forward dead-holder liveness, durable reconciliation and UI enforcement to the separate writer plan.

## Acceptance

- Two contenders serialize. Expired sessions cannot create or replace, even after handoff. Duplicate create and stale replace fail. Reads reflect committed writes within and across sessions.
- Disconnect before and after persistence must not cause blind retry, false success, stale writes or duplicate release. A new session sees authoritative records after settlement. No transaction or mirror.

## Notes

Baseline: test/guard_writer_session_test.dart. Keep locked inputs unchanged.
