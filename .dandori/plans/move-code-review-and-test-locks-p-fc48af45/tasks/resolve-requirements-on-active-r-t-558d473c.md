---
format: 2
id: "t-558d473cf69f293a34f81c3a3110c6b5"
kind: "task"
status: "done"
summary: "Use the existing module selection and binding walks for unconditional and conditional dependencies. Document the contract in the workflow guide."
parent: "s-d8f6dccc23d1f6803f118559443b16d6"
depends: []
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#verification","p-fc48af457dd80ae8e80a065fa42f4231#recheck"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:33Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T13:32:36Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T16:00:25Z","reason":"test/seam_module_binding_test.dart passes 30 of 30 on a clean copy of 4b18cc7. The unlocked test/seam_module_inputs_test.dart passes 6 of 6 and asserts modules.invalid_id for a malformed and an empty ID in every list. seam_selection, seam_registration, seam_scoped_schema and seam_binding pass. CI at 4b18cc7 passed on Ubuntu and Windows (run 51345794977). macOS got no runner and was started again."}
complexity: "complex"
seal: {"metadata":"23c73f8edbd45b9a3e93a2ffadb150ddce53f51822753ceebc9fc27f7b36e900","structure":"632131d55815554edb7ac5774fa6dcb9799dc5088c35840488bb48a606768f37","Triage":"77b11ef6645a3c8dfae6e111d0b3dc0a2b002720643db64ddf51de74d60f575b","Design detail":"26b76bc5be97ef25cd12312f0e080e04169f3600970cebf554a4af1d3890b6e4","Work":"2781e4169dbae1fc319ff102b0ade3c3e509560e5d28162e5e0a243b1b2baef6","Acceptance":"557d41f69412eb434e2b343942e8ab89f20dde06c48f34fbf776e235b86603c4","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Resolve requirements on active registrations

## Triage

components: yes | lib/src/core/modules.dart:393 | Check the complete selection before patches for unconditional inputs. Resolve effective guards, gates, reads and supplied fragments after patches before providers.
state: yes | lib/src/core/modules.dart:393 | No sorting, implicit selection, or shared mutable binding state.
concurrency: no | lib/src/core/modules.dart:393 | Read one immutable configuration per operation.
boundary: yes | lib/src/core/modules.dart:393 | Module-only requirements reject unrelated uses.
volume: yes | lib/src/core/modules.dart:393 | Reuse the six-scope index. No new registry or per-record resolution.
harm: yes | lib/src/core/modules.dart:393 | Reject invalid IDs, duplicates within a list, self requirements and missing active owners with located diagnostics. Preserve modules.missing_dependency and duplicate-owner and patch errors.

## Design detail

context: Module-only requirements reject unrelated uses.
decisions: Keep WorkflowModule.depends. Add depends only to checks, read steps, fragments and the shipped review policy validator.
interactions: Check the complete selection before patches for unconditional inputs. Resolve effective guards, gates, reads and supplied fragments after patches before providers.
state: No sorting, implicit selection, or shared mutable binding state.
limits: Reuse the six-scope index. No new registry or per-record resolution.
verification: Run test/seam_module_binding_test.dart and the relevant existing seam suites.

## Work

Use the existing module selection and binding walks for unconditional and conditional dependencies. Document the contract in the workflow guide.

## Acceptance

- Reject invalid IDs, duplicates within a list, self requirements and missing active owners with located diagnostics. Preserve modules.missing_dependency and duplicate-owner and patch errors.
- Unused registrations do not activate dependencies. Adding and removing a use changes activation. Accept reverse order and mutual requirements. Preserve output order.
- Sync, async and setup agree before provider discovery. No conditional requirements on descriptions, prime rules or section validators. Keep seam_selection, seam_registration, seam_scoped_schema and seam_binding green.

## Notes

None.
