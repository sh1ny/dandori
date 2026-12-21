---
format: 1
id: "s-6e76383331b1d89d43e635bf9e4ad955"
kind: "story"
status: "done"
summary: "The same public loader compiles versioned layouts and rules for the codec, CLI and engine."
parent: "e-59115aad62a17deb1223a0c58bf3d72b"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:51Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:21:10Z","reason":"Completed Story 2 tasks t-05966908, t-a40646f5, t-c8f95ff4, and t-ff7967c2; yaml_subset_test (+16), workflow_schema_test (+22), chapter_workflow_test (+4), all 8 Task 7 cases of default_yaml_test, workflow_test (+1), review_test (+14), execution_test (+13), and real store check pass."}
seal: {"metadata":"f60bd5f99ce4cc291800d763fca48bf61ae121615bf01f7113b7c7eef63d9468","structure":"1045d6c0f1a49d48387bbf5066c08dbffc70aad3adec02b13b32c5c1a4696e53","Scenario":"7312bde9158b35421a3ec23fd75961db2bfbe63fb28da584908655f0c11f7b90","Acceptance":"47aba537dd53dfae7ea8552d53e179b778c0816d6619aaacb712dd7136e24fda","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Compile strict workflow data and preserve the default

## Scenario

A library user loads named bytes, diagnoses an invalid file and runs either an independent format or the bundled workflow.

## Acceptance

- The same public loader compiles versioned layouts and rules for the codec, CLI and engine.
- The default remains compatible and a chapter needs no review or Dart edits.

## Notes

None.
