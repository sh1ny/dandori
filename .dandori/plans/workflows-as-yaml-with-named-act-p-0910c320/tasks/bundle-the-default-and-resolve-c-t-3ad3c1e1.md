---
format: 1
id: "t-3ad3c1e111b5fb2ca687fbd877c5bc7f"
kind: "task"
status: "done"
summary: "CI verifies source and bundle byte equality. Standalone and package create the same layouts outside the checkout. Project chapter roots use plan.md and --plan."
parent: "s-9f7290a6ae1884e601765db4f4807559"
depends: ["t-267775b4d2530b1d882b4558b051acbb"]
design: ["p-0910c320facbdc077585ae2ad576586b#loading","p-0910c320facbdc077585ae2ad576586b#schema","p-0910c320facbdc077585ae2ad576586b#patches","p-0910c320facbdc077585ae2ad576586b#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:16Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:26Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:46:02Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:47:00Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:56:31Z","reason":"Wired CLI startup to loadWorkflow with project layers, ordered --patch, symlink rejection, selected help, and mise build; CI run 50478664725 passed on ubuntu-latest, macos-latest, and windows-latest."}
seal: {"metadata":"b6778eedd80154345163e7c1dc2431a097bccefc504e7d5f1629149531922d8a","structure":"1e35180101159fb8037d5a809be2b7769c0dbb3f762516d23f3528361263d102","Work":"e6c8473dc84d43da1dce4044cda247303ba024bb412f5bd742a5a5fd3212134d","Acceptance":"510f5eb179e73a86686e64db42b24482ca2e04748cf3645578a121b0edb8d9fa","Notes":"97f69e73192a559537d0ef4eac1fb930b7ebec0b2ec9e6c41556ba7a2a0a709c"}
---
# Bundle the default and resolve CLI project layers

## Work

Wire package and standalone startup to the public loader. Add a reproducible mise build for the standalone CLI and exact bundled YAML bytes. Resolve project configuration by root, explicit layers from invocation directory and reject linked project files.

## Acceptance

- CI verifies source and bundle byte equality. Standalone and package create the same layouts outside the checkout. Project chapter roots use plan.md and --plan.
- Repeated CLI patches override in order. Invalid or missing layers, incompatible existing records and missing grants fail before mutation with correct plain and JSON diagnostics. Help outside a store stays independent.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.
- Selected help reflects the effective workflow and patches, not the package default. Refuse linked project configuration. On Windows, dart:io Link.create makes directory junctions, not file symlinks. A true workflow.yaml file link needs a separate native facility and cannot assume symlink privilege or Developer Mode on hosted runners. The Windows junction case therefore covers only the .dandori store boundary, not the file guard. Exercise the workflow.yaml file itself on Linux and macOS and require the same file refusal on Windows.

## Notes

Astra owns the locked tests in `test/workflow_native_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
