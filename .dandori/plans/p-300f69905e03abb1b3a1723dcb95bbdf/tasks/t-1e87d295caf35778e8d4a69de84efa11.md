---
format: 1
id: "t-1e87d295caf35778e8d4a69de84efa11"
kind: "task"
status: "done"
summary: "Isolate pull request runs and publish checkout identity"
parent: "s-31e2f3f8e747777bd8ec870cce73882d"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#ci","p-300f69905e03abb1b3a1723dcb95bbdf#finish","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:16:58Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:32Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:06Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T12:55:10Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:11:42Z","reason":"Opus passed story s-31e2f3f8 (53350dc) in round 1; CI passed on runs 50490130533, 50491234216, 50491246947, and 50491257843 across ubuntu, macOS, and Windows; three overlapping PR runs recorded in s-31e2f3f8 Notes."}
seal: {"metadata":"172c70475bda322ee8c5b6232016b7f1bcba41e36bee6d196701e192721cebc7","structure":"2e41b8d1ec0c27919b6ec98f567f0bf3774aa0ebac5ff971225b217e28a20835","Work":"a4b8047f28cbde4925c32f14a419526f8b1659a1ea36cdfed712e596a96f7f87","Acceptance":"4f6bdd1b559f5cbdb19251e0334bcd7c03e1486b6f9edaacfd3aefce6680a024","Notes":"430f85c808cd1f872804d437274e6a54e39d0b84d808d0d28bc52442f092f10a"}
---
# Isolate pull request runs and publish checkout identity

## Work

Give each PR run its own concurrency group without cancellation. Preserve main, dispatch, matrix and permissions. Publish checked-out SHA, PR head, run and attempt in the Actions summary. Use a shipped Dart formatter for those facts exercised by the fixture test.

## Acceptance

- PR and direct run summaries distinguish tested and event commits and reject missing identities.
- The assignee checks three overlapping updates on the implementation PR and records the evidence in CI story Notes before closure. Coordinator records first observed main overlap after merge in the release report. Do not manufacture pushes.
- As part of this task remove only the pending tag from `test/ci_identity_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/ci_identity_test.dart` and supporting fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling. For each of three overlapping runs, link the executed Actions step showing tool/ci_identity.dart, its checkout argument and its resulting run, attempt, checked-out SHA and event head summary. Compare against the actual checkout and event. A formatter unit test or a workflow file alone is not evidence.
