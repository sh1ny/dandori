---
format: 1
id: "t-3ad3c1e111b5fb2ca687fbd877c5bc7f"
kind: "task"
status: "open"
summary: "CI verifies source and bundle byte equality. Standalone and package create the same layouts outside the checkout. Project chapter roots use plan.md and --plan."
parent: "s-9f7290a6ae1884e601765db4f4807559"
depends: ["t-267775b4d2530b1d882b4558b051acbb"]
design: ["p-0910c320facbdc077585ae2ad576586b#loading","p-0910c320facbdc077585ae2ad576586b#schema","p-0910c320facbdc077585ae2ad576586b#patches","p-0910c320facbdc077585ae2ad576586b#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:16Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:26Z","section":"Acceptance"}
seal: {"metadata":"3947cd96fe49a0d769adfa34a64235a2fbbde4968e52d2f1e5fc7a0efe6f7260","structure":"1e35180101159fb8037d5a809be2b7769c0dbb3f762516d23f3528361263d102","Work":"e6c8473dc84d43da1dce4044cda247303ba024bb412f5bd742a5a5fd3212134d","Acceptance":"082f624b435aa59f82b4a766482b9988bc91a01a9159a1c5770a9b21b6e494fc","Notes":"97f69e73192a559537d0ef4eac1fb930b7ebec0b2ec9e6c41556ba7a2a0a709c"}
---
# Bundle the default and resolve CLI project layers

## Work

Wire package and standalone startup to the public loader. Add a reproducible mise build for the standalone CLI and exact bundled YAML bytes. Resolve project configuration by root, explicit layers from invocation directory and reject linked project files.

## Acceptance

- CI verifies source and bundle byte equality. Standalone and package create the same layouts outside the checkout. Project chapter roots use plan.md and --plan.
- Repeated CLI patches override in order. Invalid or missing layers, incompatible existing records and missing grants fail before mutation with correct plain and JSON diagnostics. Help outside a store stays independent.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.
- Selected help reflects the effective workflow and patches, not the package default. Refuse linked project configuration. Windows file symlinks require privileges, so exercise a directory junction at .dandori containing a valid workflow.yaml there; use a linked file on Unix.

## Notes

Astra owns the locked tests in `test/workflow_native_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
