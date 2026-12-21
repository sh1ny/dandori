---
format: 1
id: "t-29396c8e9dd09f9e5d98e87af3228b0c"
kind: "task"
status: "done"
summary: "Settle earlier blockers and enforce later-round scope."
parent: "s-c8e68d859c718f86c5859e215cecd71e"
depends: ["t-3a553c21875b033163892fbb7137fc2f"]
design: ["p-df2e940137f2e6eb769d669433a77e72#rounds","p-df2e940137f2e6eb769d669433a77e72#diff","p-df2e940137f2e6eb769d669433a77e72#findings","p-df2e940137f2e6eb769d669433a77e72#verdict","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:29Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:12:36Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:13:30Z","reason":"Wired later-round diff scope checks, deletion-only old citations, blocker decisions, and numeric finding sort; test/review_decisions_test.dart (7 tests) passes."}
seal: {"metadata":"a8dcccde9b678117bf605f5d07b8570118b078c6772520e07d98451b8f8b9e3a","structure":"906cb195fef5e3620bc914dd0bd5998da22b325bf1b4eecb0aab2f0ebc391a3e","Work":"42a6ab524da34a8cf065f5e6e87a7aca4bd03a3ac953b7d98897e3605bc8183c","Acceptance":"13dadc0f89fb78860e0c08d30db570dc7ff1813063ebe3f8891d7c492e177b18","Notes":"10350624b53f0c9988ec588c8fad0263dd7e68a27c2394403bbd7569ba455985"}
---
# Settle earlier blockers and enforce later-round scope

## Work

Use registered default workflow checks to match decisions to outstanding IDs and classify new findings using the computed diff.

## Acceptance

- A shifted but unchanged line cannot support a new major blocker. A critical one can block. Changed lines and deletions can support major blockers. Invalid old citations fail.
- An open blocker survives an empty diff. Require exactly one valid decision per open ID and reject closed or advisory IDs. Include earlier findings and decisions in numeric order.

## Notes

Astra owns the locked tests in `test/review_decisions_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
