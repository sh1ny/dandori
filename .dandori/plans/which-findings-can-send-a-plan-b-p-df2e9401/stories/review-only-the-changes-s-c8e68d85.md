---
format: 1
id: "s-c8e68d859c718f86c5859e215cecd71e"
kind: "story"
status: "done"
summary: "A returning reviewer checks the edits and previous objections without reading the whole proposal again."
parent: "e-2d444edbcd0ffd701f496f57e87c356a"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:27Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:15:42Z","reason":"Completed t-3a553c21, t-29396c8e, and t-d9ca91fb; review_diff_test.dart, review_decisions_test.dart, review_replay_test.dart, and review_replay_extra_test.dart pass."}
seal: {"metadata":"49751dc9926568b7d081fe75732fd55f8ca6b44f26d8b1270b1d0e2e9cf1c760","structure":"09c8d5e30ae38843a61b6f489d4e81a720ef8138fa3eab58a70081b2e926fe4b","Scenario":"e5da8c099a0bbad89f29fff2eae0ca1337c19927eaf2724e6ff714eb43ed0489","Acceptance":"d2dc06be140b6f2a624139ff926ac6c860d0928fe4b1c198be97387b1d50d36c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Review only the changes

## Scenario

A returning reviewer checks the edits and previous objections without reading the whole proposal again.

## Acceptance

- The packet compares against the last completed round, even across a withdrawal or a revision.
- The reviewer must account for each outstanding blocker.

## Notes

None.
