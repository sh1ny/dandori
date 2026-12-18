---
format: 1
id: "s-8c821caddd37111b3284654bb26e6c11"
kind: "story"
status: "done"
summary: "An author states the risk bar and the owner sees all advice before accepting the reviewed revision."
parent: "e-2d444edbcd0ffd701f496f57e87c356a"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:30Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:23:40Z","reason":"Completed t-b2fcbb82, t-75671f19, and t-4d952c52; review_risk_test.dart, review_advice_test.dart, review_creation_test.dart, draft_test.dart, and cli_test.dart pass."}
seal: {"metadata":"e3f6c2f3d4f74ef43af5b8133121175434eaab687a48b6f80f32a608470f8502","structure":"08f6beed7ed728677d1f0efd346aacaa37eb1d44defd409fb0e5aa07d6a39236","Scenario":"d18887c695a56a9a3851d5299c16746d0062d63d51a6df69c34148705a96f174","Acceptance":"22a80870ee8ab576fffaa66de4ddf663815441c17c20248d95490422558fdfc8","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Show the owner what remains

## Scenario

An author states the risk bar and the owner sees all advice before accepting the reviewed revision.

## Acceptance

- Risk participates in review and locks.
- Advice survives Notes edits and never creates work on its own.

## Notes

None.
