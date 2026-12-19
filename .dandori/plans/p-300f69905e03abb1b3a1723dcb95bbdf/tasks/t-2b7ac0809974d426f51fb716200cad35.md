---
format: 1
id: "t-2b7ac0809974d426f51fb716200cad35"
kind: "task"
status: "done"
summary: "Derive task risk and resolve design detail"
parent: "s-3bd27973aa2e2e1b7374d8b5e40f7796"
depends: ["t-1407ec450ae095581feca209663a900d"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#levels","p-300f69905e03abb1b3a1723dcb95bbdf#workflow"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:02Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:11Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:11:49Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:27:30Z","reason":"Opus passed story s-3bd27973 at c3cc9e2 in round 1; follow-up commit a625d2f only moves triage answer words and tier names into workflow data and removes unused levelByRank; CI run https://github.com/sh1ny/dandori/actions/runs/50492886736 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"a4eaa90d81cd2a34518169f160c6118da00ceba4f100aae552a5beaf5cda598d","structure":"90f2b1f6315004a4fe3f9b35faf80d18687310030021732fdbb0704c79683a0d","Work":"6523d7e14cc41269d337a2a07510fb99d66bedc3a04939faa96ae983377ab00d","Acceptance":"377b6582bf504d7da075eb689151c4edcf2661f2c86ec64666754eeaf6a413c2","Notes":"060a73f851a9605014526bd8571abc86262ef759e81fb0d5e9b3402cf78085cc"}
---
# Derive task risk and resolve design detail

## Work

Add task format 2 with sealed Triage, Design detail and immutable complexity. Resolve links in the accepted plan and expose citations, risk and tier in show and next.

## Acceptance

- Validate all rows, references and complexity on create and read. Full tasks under light or older plans can supply local detail. Forbid rating edits. Direct tasks still work.
- Reuse declared profiles, not default labels in the engine.
- As part of this task remove only the pending tag from `test/task_triage_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/task_triage_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
