---
format: 1
id: "t-c2b6c5bb5827e3f290b0fb3a484fb3bf"
kind: "task"
status: "done"
summary: "Switch creation formats and verify mixed-store compatibility"
parent: "s-da33224b47ce6e5db30b137bf2f28541"
depends: ["t-c52117308710b0c1ee7cd64fe5d478b8","t-70c86b954e0a8e040ba70d32d508cf25"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#verification","p-300f69905e03abb1b3a1723dcb95bbdf#finish","p-300f69905e03abb1b3a1723dcb95bbdf#approval","p-300f69905e03abb1b3a1723dcb95bbdf#skills"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:29Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:44:05Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:52:08Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:59:57Z","reason":"Switched default creation formats (plan: 3, story: 2, task: 2) in default.yaml and default_workflow_bundle.dart, removed the final pending tag from test/review_cutover_test.dart, retired --exclude-tags pending from test-all and test/toolchain_test.dart (zero pending tags left), applied legacyFormats only to prior creation fixtures, verified real store via mise run cli -- check (OK: plan: 4, epic: 4, story: 19, task: 60), and passed unfiltered 3-platform CI run 50514144921 (https://github.com/sh1ny/dandori/actions/runs/50514144885 -> 50514144921)."}
seal: {"metadata":"d393a5a0ee7ed5dcf174d4a054f5951a375479127fa03e6ce5ebd98d0e2acc76","structure":"7e0226944c483d5043242a9ca8c3943b4c11fb6e20316eb9c2d06fad7eaf5cbc","Work":"19ba1a873363c5a92f442b0c146866beed04b2e29032ee19b16b257ece40f766","Acceptance":"f702a775e13a369068efab40f2a2c467acf303e1868e474b3b920f08347fb3bd","Notes":"b0a8780c4b9665bd0aa84791e7b2618c3bbf7a9678aef58d4fd361427555cd30"}
---
# Switch creation formats and verify mixed-store compatibility

## Work

Enable plan 3, task 2 and story 2 in the shipped YAML and bundle. Update obsolete creation assumptions in earlier tests by agreement with Astra and the owner; retain legacy replay cases. Check the real store separately.

## Acceptance

- Unpatched defaults complete the new flow. Old live and closed work, older plans and channels remain valid without migration. No implicit Git or approval in unrelated workflows.
- Package and standalone agree. Record the separate store check and coordinator review and CI evidence in this final story.
- As part of this task remove only the pending tag from `test/review_cutover_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests. Retire the pending exclusion from test-all and its runner assertion, and verify no pending tags remain before cutover.

## Notes

Astra locks `test/review_cutover_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling. Owner approval is required before starting this task. Review test/support/legacy_formats.dart with Astra and the owner first. Apply legacyFormats only to prior creation fixtures (legacyProject for Session tests, the patch for configured runners and legacyPatchArgs for package and native CLI). Retain the original layout assertions against the patched workflow and use review_cutover for the unpatched defaults. Do not blanket-patch replay or custom workflows.
