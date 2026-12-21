---
format: 1
id: "t-bf4d7d870186b76e2a3a5d006e713b62"
kind: "task"
status: "dropped"
summary: "Route exhausted rounds to the declared handoff"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-d347f9de487843a8777f6ce8728b8359"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#reports"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:28Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T12:39:09Z","reason":"Owner chose on Orca item 554 to drop and recreate this task so its dependencies match what its tests need (breakdown review round 1); Ormy records it for the owner."}
seal: {"metadata":"ccd6e51927f8f7f2503e5ec79ffd1bbf6e8ee6605e5ee501ad1646788b1359c7","structure":"3f8132ec7e959553f4cb08128e6477f8cc7ebd8f57158378348c2d3902951326","Work":"259eb7c87210949596525c279808125c34706a9ce06fd8be5bd71dcaebe5dbd3","Acceptance":"87f471c85f043e42fb1f7fc17269fd26e48f57acb2db00279ef8068fdb0683a2","Notes":"623f089707faca12f1ba98fba2b3ab283728601232fe82d1436c77c5afe0b435"}
---
# Route exhausted rounds to the declared handoff

## Work

Count committed global and batch verdicts and lifetime returns. Route last request or last-pass revision to the configured exit, release only through an authorized transition. Preserve owner drop and blocked ancestor rules.

## Acceptance

- Third pass can finish. Third request requires owner reassignment to a different implementing pair. A patched limit and person-only release work without engine edits.
- Withdrawal, preview, restart and release never forget blockers or replenish lifetime budget. Replay rejects an invalid route.

## Notes

Astra locks `test/review_rounds_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
