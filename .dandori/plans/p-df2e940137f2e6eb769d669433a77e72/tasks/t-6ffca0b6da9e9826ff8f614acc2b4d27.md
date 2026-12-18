---
format: 1
id: "t-6ffca0b6da9e9826ff8f614acc2b4d27"
kind: "task"
status: "done"
summary: "Generate command help from the selected workflow."
parent: "e-2d444edbcd0ffd701f496f57e87c356a"
depends: ["t-4d952c5265fff94445fab25733fe8c57"]
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:51Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T19:03:51Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T19:05:09Z","reason":"Generated --help directly from the selected workflow and check registry without requiring a store; test/workflow_help_test.dart (2 tests) passes."}
seal: {"metadata":"e2e3ec53bdbbc714e8032944b060899435462d056920c513c13f9dcc6b393fc2","structure":"e1bad3ad1e8bbb215ff9cb4f8428ce7de3dd4b482a40d3e9af32351aabf40fe6","Work":"60e2a1328c0d56137216a75ab59d0bae124e39e03a9f2bbc382e9cfe7ff66ca2","Acceptance":"3f576a5686684bebf4d52eebed77505c2320d6feda6b8b29f01c85df13fee523","Notes":"b34d5bf97ae97b29bfe982dfcd1257bf02a24e8fe9c8dcd1c3a6982d68b3dd25"}
---
# Generate command help from the selected workflow

## Work

The owner approved this addition outside the accepted plan text on 2026-12-18 in Orca item 535. Make --help describe the selected workflow without opening a store. Derive kinds, actions, actor roles and evidence options from the workflow instead of listing default names.

## Acceptance

- The installed CLI prints help on stdout with exit 0 outside a project. No store or terminal input is needed.
- Help associates each action with its actor role and evidence options. A renamed custom workflow shows its own kinds, actions and options without default-only names.

## Notes

Astra owns the locked tests in `test/workflow_help_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
