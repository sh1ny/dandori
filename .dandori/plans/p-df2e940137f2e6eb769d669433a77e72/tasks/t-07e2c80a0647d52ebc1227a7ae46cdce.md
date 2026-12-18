---
format: 1
id: "t-07e2c80a0647d52ebc1227a7ae46cdce"
kind: "task"
status: "done"
summary: "Check structured reports and first-round verdicts."
parent: "s-b9e0d5dd45926796ee45ede81b02b9c4"
depends: ["t-d373f00ce0f39c0996d85638d1b11cb7"]
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#rounds","p-df2e940137f2e6eb769d669433a77e72#findings","p-df2e940137f2e6eb769d669433a77e72#verdict","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:26Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:04:32Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:08:35Z","reason":"Implemented reviewVerdict prepare and replay checks, structured report JSON validation, snapshot storage, and verdict selection; test/review_report_test.dart (23 tests) and test/review_packet_test.dart (4 tests) pass."}
seal: {"metadata":"c276001b5144f526532542fac1725e30367a22b18ad0853743bf643676476ebf","structure":"1d84b61f5ebf34e6e45673ddb20451ac1683dcebdb08e7339b504feb6ad41ca6","Work":"5274812ab195e856e39553bd2a13b85d319299599a31a2c4d2c22228c6a93851","Acceptance":"f95d220cd372ef51cd96a77c47488267d640f8f7239bd2716b78be2184cd0f4f","Notes":"fcc281a8d000cb21e413352af405056b7a3ba9642b33b414b79afae677fb9f67"}
---
# Check structured reports and first-round verdicts

## Work

Read report JSON from the existing text input. Bind it to the active submission. Use default workflow checks for findings, citations, reviewer identity and verdicts.

## Acceptance

- Reject stale packet fields, stale writes, self-review, missing evidence, malformed fields, duplicate keys and invalid first-round citations without writing.
- Only major or critical findings in the four allowed classes justify a request. Advice alone passes unless a blocking question remains. A blocking question permits a request without a blocker.
- A request or pass stores the report and snapshot in one event. Pass locks match the reviewed content. A preview writes nothing.

## Notes

Astra owns the locked tests in `test/review_report_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
