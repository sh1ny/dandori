---
format: 1
id: "t-a40646f5eda8f0dee3fd7ff782587ab1"
kind: "task"
status: "done"
summary: "Invalid versions, properties, types, duplicate IDs, unsafe directories, collisions and broken references give a source and location even for an empty store."
parent: "s-6e76383331b1d89d43e635bf9e4ad955"
depends: ["t-0596690895fc3193893cccb0408f0bef"]
design: ["p-0910c320facbdc077585ae2ad576586b#schema","p-0910c320facbdc077585ae2ad576586b#loading","p-0910c320facbdc077585ae2ad576586b#graph"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:53Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:32Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:04:21Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:09:50Z","reason":"Implemented strict workflow YAML schema validation, reachability/acyclicity checks, immutable Workflow compilation, and loadWorkflow; test/workflow_schema_test.dart passes (+22)."}
seal: {"metadata":"0627e7fb8d45847e7da19870845d2aebc6928d66aee0028b17eff7b83ee820d4","structure":"63c553f193278778a4eb217546a0de970762fd4441fc2c478f6c4b638d779e00","Work":"d5e94f0f760fbcd48edf65712e5be96b646494115d9517ca29d03999c28b1ad8","Acceptance":"47e8ee78cf4da71dcca847701e9993d25fc6cfb0318bfc089cebbbdd8407ae42","Notes":"e19a693503a954b6f845a86348939de11b5ed7bfc7e072f202d39d08c2fc560e"}
---
# Validate and compile named workflow sources

## Work

Expose the versioned runtime schema, immutable compiled model and configured runner. Validate sources before opening a write transaction. Resolve every kind, format, step, field, layout, reference and command.

## Acceptance

- Invalid versions, properties, types, duplicate IDs, unsafe directories, collisions and broken references give a source and location even for an empty store.
- Enforce one root, safe distinct prefixes and directories, valid creation formats, reachability, terminal states, deterministic edge identity and final fallback.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.
- Reject two different edges with the same ID in one transition even when their sources differ. Distinguish that case from a repeated YAML key.

## Notes

Astra owns the locked tests in `test/workflow_schema_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
