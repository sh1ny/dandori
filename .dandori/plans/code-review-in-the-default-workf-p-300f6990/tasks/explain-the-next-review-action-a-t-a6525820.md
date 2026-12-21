---
format: 1
id: "t-a6525820dd4228e600f28871fd142890"
kind: "task"
status: "dropped"
summary: "Explain the next review action and CI sequencing"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-bf4d7d870186b76e2a3a5d006e713b62","t-537c7f09f90bb4f5a730a299179ca5c1","t-4517ce11af7ac627c8722018e09b809c"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#finish","p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#skills","p-300f69905e03abb1b3a1723dcb95bbdf#reports"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:33Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T12:39:03Z","reason":"Owner chose on Orca item 554 to drop and recreate this task so its dependencies match what its tests need (breakdown review round 1); Ormy records it for the owner."}
seal: {"metadata":"34f1273f142ca1313e49f1a438602adab424e7a4ca98c8a238f9c8867efa7f86","structure":"5ac4a5566a4781b79168a4b7fba20c1173233c9c1d9339d9856ebcd8588edffa","Work":"119c4c141a84ec40f48ea9eeeadbe87af511374b43cc01a5edb8eaf1125d5bf6","Acceptance":"ab6e5c389800e18d567f6d1947c73deaeec46c31759d622ce7f77804942bc1e4","Notes":"026de8e4055a44dabffdc85c1698ff959d567e8caac114696f2b66574bb99194"}
---
# Explain the next review action and CI sequencing

## Work

Generate actionable plain and JSON help, show, next and parent hints from the selected transitions. Provide structured run guidance: secure a successful run on the pass-record head before committing the next story or dispatch on a ref at that head (2.1).

## Acceptance

- Give actor, revision, command, input, roles, blockers, handoff and CI prerequisites at their steps. Never claim CI success without evidence or close a parent automatically.
- Bind guidance to workflow handlers and skill pins, not default command strings.

## Notes

Astra locks `test/review_guidance_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
