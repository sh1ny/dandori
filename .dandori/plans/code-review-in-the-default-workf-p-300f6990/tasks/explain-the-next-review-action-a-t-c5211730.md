---
format: 1
id: "t-c52117308710b0c1ee7cd64fe5d478b8"
kind: "task"
status: "done"
summary: "Explain the next review action and CI sequencing"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-7a1582a36873830b1d1a76b4e655b105","t-8368beb4a3fea01f34ba318aaa5ffcc1","t-53e6013851c7be5642d8676ebb2f8087"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#finish","p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#skills","p-300f69905e03abb1b3a1723dcb95bbdf#reports"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:28Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:44:01Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:09:24Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:27:10Z","reason":"Implemented workflow-driven code review guidance, readCommandOptions help, blocked-parent prerequisite fix, and all 5 Opus s-f21521a6 items in f0a5f58 and d3ea6c7; CI run 50510758423 green on all three platforms."}
seal: {"metadata":"84dd801327b67f7b56ea853ac9e5d0a8a51b7b22864ab57c4ae3148d845c6e37","structure":"5ac4a5566a4781b79168a4b7fba20c1173233c9c1d9339d9856ebcd8588edffa","Work":"119c4c141a84ec40f48ea9eeeadbe87af511374b43cc01a5edb8eaf1125d5bf6","Acceptance":"237903259caa3032f4303efa57b5026f0008a69f4af7983fe3cf4e6dd13a374f","Notes":"82cab59d0d29e2ec3477aea069aaa2c49d09bc596cf7ddbab65302c5dd9f4600"}
---
# Explain the next review action and CI sequencing

## Work

Generate actionable plain and JSON help, show, next and parent hints from the selected transitions. Provide structured run guidance: secure a successful run on the pass-record head before committing the next story or dispatch on a ref at that head (2.1).

## Acceptance

- Give actor, revision, command, input, roles, blockers, handoff and CI prerequisites at their steps. Never claim CI success without evidence or close a parent automatically.
- Bind guidance to workflow handlers and skill pins, not default command strings.
- As part of this task remove only the pending tag from `test/review_guidance_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_guidance_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling. Integrate discovery with packet, limits and finish guidance. Test third-pass finish preview here, where the limit and finish paths join.
