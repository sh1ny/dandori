---
format: 1
id: "t-378332a2db334a03614e9c8f2d2bde81"
kind: "task"
status: "dropped"
summary: "Switch creation formats and verify mixed-store compatibility"
parent: "s-da33224b47ce6e5db30b137bf2f28541"
depends: ["t-a6525820dd4228e600f28871fd142890","t-70c86b954e0a8e040ba70d32d508cf25"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#verification","p-300f69905e03abb1b3a1723dcb95bbdf#finish","p-300f69905e03abb1b3a1723dcb95bbdf#approval","p-300f69905e03abb1b3a1723dcb95bbdf#skills"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:35Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T12:38:54Z","reason":"Owner chose on Orca item 554 to drop and recreate this task so its dependencies match what its tests need (breakdown review round 1); Ormy records it for the owner."}
seal: {"metadata":"0a07f7e38511ebb9e2da76429403eeca12159b8030495366965df22a52a61400","structure":"7e0226944c483d5043242a9ca8c3943b4c11fb6e20316eb9c2d06fad7eaf5cbc","Work":"19ba1a873363c5a92f442b0c146866beed04b2e29032ee19b16b257ece40f766","Acceptance":"f7050543cd7f511cd4bdf1d5eb15e0ecd0151f76520219f57954b0ecfaa12fb3","Notes":"d653700045fd0724c52b8f982415396fc269daa53c5e3e4ce7f42ad1c370644a"}
---
# Switch creation formats and verify mixed-store compatibility

## Work

Enable plan 3, task 2 and story 2 in the shipped YAML and bundle. Update obsolete creation assumptions in earlier tests by agreement with Astra and the owner; retain legacy replay cases. Check the real store separately.

## Acceptance

- Unpatched defaults complete the new flow. Old live and closed work, older plans and channels remain valid without migration. No implicit Git or approval in unrelated workflows.
- Package and standalone agree. Record the separate store check and coordinator review and CI evidence in this final story.

## Notes

Astra locks `test/review_cutover_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
