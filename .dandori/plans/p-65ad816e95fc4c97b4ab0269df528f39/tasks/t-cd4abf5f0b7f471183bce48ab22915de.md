---
format: 1
id: "t-cd4abf5f0b7f471183bce48ab22915de"
kind: "task"
status: "done"
summary: "Check ownership, dependencies and design references before returning a snapshot."
parent: "s-615b07599dd64eb0ac2dd8aabcd50318"
depends: ["t-e842fba7caf64256b297077c40e1c730"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#records","p-65ad816e95fc4c97b4ab0269df528f39#markdown","p-65ad816e95fc4c97b4ab0269df528f39#states","p-65ad816e95fc4c97b4ab0269df528f39#store"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:01Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:02Z","reason":"Implemented in commits a830c3c and 3069d7a and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"1b3f064d472d9956f99bd929e360841fe77adfad58b524a856b421ee4a78b100","structure":"2edff3cec7aac928f03a80ae67e7c73b2e6ccb7b7291b603b827b3ce69ad4466","Work":"0e8e7ff9e8059d6ad8f278cffbe13918db5e4ed897d185e88f6863f5a1c3b3c0","Acceptance":"3ec512ac7f9c5016655824bd3f5a841493bd50d9491b94779d008c78578b9f9b","Notes":"854f4bb20428e99ec8c349e52a286fc0693720abff31d70b6c7b42b0fb7d0cf7"}
---
# Validate the work graph

## Work

Implement check over a store snapshot and return actionable diagnostics. Check current states as well as local record history.

Read allowed children, eligible parent states and dependency permissions from `KindSpec`. Give the generic engine named checks for relationships that require the whole snapshot.

## Acceptance

- Direct and mixed-depth children are valid only under the correct plan. Missing parents, premature children, duplicate IDs, bad references and dependency cycles fail.
- An active task with unfinished dependencies and a finished parent with live or no done children fail. Errors identify the item and explain how to repair it.
- The graph validator uses the selected workflow for parent and child kinds and state categories. The named child completion check enforces the same rule during validation and finish.

## Notes

Astra owns the locked tests in `test/graph_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
