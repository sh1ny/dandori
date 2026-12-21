---
format: 1
id: "t-7dc5d78e5a166f17d112bb2a556164ec"
kind: "task"
status: "done"
summary: "Return data.parent and matching plain guidance with identity, kind, title, role, person, revision, evidence command and prerequisite even with ready work elsewhere."
parent: "s-7c5d3ad4badb0b0962be48d60a0453db"
depends: []
design: ["p-0910c320facbdc077585ae2ad576586b#handoff"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:47Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T09:51:32Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T09:52:56Z","reason":"Implemented parent completion hints on child closure and shared waiting-parent guidance in next; test/parent_hint_test.dart passes (+7)."}
seal: {"metadata":"75685226b76cafd93b52323afc51b168681cdc079d60092e8dff9939dbc26e0b","structure":"dc46c70a8077b1adcee9aea52c877670fdc998dfd65e02910764b2a50b6dc39e","Work":"79eefc27014efa16a9e4ca9ba631948415cb0e05386ebcd408ec39862e17afeb","Acceptance":"9c106a159eeb0df2ef69e5bb802175917b25ca3860c157708d7a790d22355c73","Notes":"e2a6d7acc9a954134722ce71ec6e9d752fe644b9cc90b42b49b5011b7ba56049"}
---
# Report the waiting parent after child closure

## Work

Build completion guidance from the resulting snapshot. Reuse it for waiting parents in next. Advice 1.2: closing a root has no hint; closing its last child absolutely does.

## Acceptance

- Return data.parent and matching plain guidance with identity, kind, title, role, person, revision, evidence command and prerequisite even with ready work elsewhere.
- Show blocked and all-dropped prerequisites. A live sibling, failed write, dry run or closing the root emits no hint; only the child changes.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.

## Notes

Astra owns the locked tests in `test/parent_hint_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
