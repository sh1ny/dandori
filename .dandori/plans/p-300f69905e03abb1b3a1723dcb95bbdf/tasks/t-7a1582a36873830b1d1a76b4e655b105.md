---
format: 1
id: "t-7a1582a36873830b1d1a76b4e655b105"
kind: "task"
status: "done"
summary: "Route exhausted rounds to the declared handoff"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-3405354eff2ea555ed8b2e72bfbaf7b4"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#reports"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:25Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:54Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T15:43:22Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T15:52:23Z","reason":"Implemented code review round limits, handoff reassignment, and owner authorization in d615d04; CI run 50506919292 green on all three platforms."}
seal: {"metadata":"72dab16435724f6f9032e0288b7159fb915d5f4d763188b6347f45d320198c58","structure":"3f8132ec7e959553f4cb08128e6477f8cc7ebd8f57158378348c2d3902951326","Work":"259eb7c87210949596525c279808125c34706a9ce06fd8be5bd71dcaebe5dbd3","Acceptance":"6e3f9317ba05963600fde6a33bfefc094d6591f1cf76268484fa37b9b87f5452","Notes":"83b571c158ed164d143b745695b8e0538f9ff6af1ac5cba5fe891a67438561ff"}
---
# Route exhausted rounds to the declared handoff

## Work

Count committed global and batch verdicts and lifetime returns. Route last request or last-pass revision to the configured exit, release only through an authorized transition. Preserve owner drop and blocked ancestor rules.

## Acceptance

- Third pass can finish. Third request requires owner reassignment to a different implementing pair. A patched limit and person-only release work without engine edits.
- Withdrawal, preview, restart and release never forget blockers or replenish lifetime budget. Replay rejects an invalid route.
- As part of this task remove only the pending tag from `test/review_rounds_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_rounds_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling. Verify packet counts and blocker carryover here. The third-pass finish preview is checked where limits and finish join.
