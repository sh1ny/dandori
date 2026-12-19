---
format: 1
id: "t-b45fa464c4dde9096ae246b926d0c8bb"
kind: "task"
status: "done"
summary: "Run the patched publishing cycle through the native binary"
parent: "s-87d4308bdbcab2748d1555673ae72061"
depends: ["t-70c86b954e0a8e040ba70d32d508cf25"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#ci","p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#approval","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:12Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:33Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:15:39Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:15:45Z","reason":"Enabled native publishing_cycle_test.dart in 2a5f687; CI run https://github.com/sh1ny/dandori/actions/runs/50497318609 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"08209d32c8ab48099b1aee972e11549563dae452b79764941090995cd56f86ac","structure":"81aef12282827cd6e87f0abeaae7c87721afb21d571e87dab9bdfc71e197b75c","Work":"f5358b4874d51a04816e1e373818acf8b44684267d57667948488da95a769e15","Acceptance":"7944565ccbf3d8c5ae6be1f97acfe36a631b5ddd14e55d42c12e2e5f843ff9ad","Notes":"55a58e9ce60a6f82422b939a3ebf2b56c1ef96e40375411f3734218b87f35528"}
---
# Run the patched publishing cycle through the native binary

## Work

Exercise the independent volume and entry fixture after build-native on every CI OS. Fix default-name coupling in loader, actions, discovery, replay and guidance where exposed.

## Acceptance

- Unpatched bound refuses the extra correction. Patched cycle exercises alternate grant, rename, writable assurance and protected constant, then closes and reopens cleanly.
- No engine branch on default names and no seeding history.
- As part of this task remove only the pending tag from `test/publishing_cycle_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/publishing_cycle_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
