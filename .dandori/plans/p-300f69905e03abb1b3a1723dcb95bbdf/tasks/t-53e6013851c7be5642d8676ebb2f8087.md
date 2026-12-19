---
format: 1
id: "t-53e6013851c7be5642d8676ebb2f8087"
kind: "task"
status: "done"
summary: "Name the current skill at each handoff"
parent: "s-896c77be365303d72a0a610359e5ec60"
depends: ["t-de0e54c94a770986d5f56e9bdddc40c5"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#skills","p-300f69905e03abb1b3a1723dcb95bbdf#workflow"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:07Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:41:21Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:23Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:05:30Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:05:34Z","reason":"Code landed in ae49637 and 2e7c7fb before start was recorded due to coordinator ordering instruction; Opus passed s-896c77be at 2e7c7fb in round 2; CI run https://github.com/sh1ny/dandori/actions/runs/50495477986 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"78f976c619cf81973d2f7bf2c0397519f15619ad399468361c97c251220356e4","structure":"f88bb7f6446890d48fd9636186921113e2ca457c4cea8b93ceec91f5846d48e8","Work":"f8b6db4bdb39d92bfe294aa24bd8ac0221c303b4a47af6834f36398c97ba29cd","Acceptance":"e22a2035fabef8dbadb9393c1969bff46caceb9c4d94277dbb14f466d83d5c19","Notes":"364a8319249289c8e4c0799c405f4124a4342281d130e0fd9f94d189d5635d38"}
---
# Name the current skill at each handoff

## Work

Resolve the active step skill in plain and JSON show, next and parent hints, including work before start. Keep human decisions explicit.

## Acceptance

- Give ID, version and setup hint without instructions. Patched steps select different skills and unbound steps need none.
- The engine uses step bindings, not a kind-to-skill switch.
- As part of this task remove only the pending tag from `test/workflow_discovery_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/workflow_discovery_test.dart` and supporting fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
