---
format: 2
id: "t-704b49ef3b4db4279f1863d89800c02a"
kind: "task"
status: "done"
summary: "Limit public workflow access, including graph.workflow, to the owner and its direct unconditional and active registration inputs. Extend the callback type guard separately from locked tests."
parent: "s-d8f6dccc23d1f6803f118559443b16d6"
depends: ["t-558d473cf69f293a34f81c3a3110c6b5"]
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#verification","p-fc48af457dd80ae8e80a065fa42f4231#imports","p-fc48af457dd80ae8e80a065fa42f4231#recheck"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:35Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T16:00:35Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T16:10:13Z","reason":"Callback views expose only the module's own settings and its declared inputs. Built in 5a464ab. seam_module_views 23/23 and seam_module_inputs 15/15 pass locally."}
complexity: "complex"
seal: {"metadata":"42ca39cfd54d60dead0452615b0184db895cd5021f9fdc2cc476dd30986f127f","structure":"f19435684b0ae4cf8290fca2f039967052c1387e515d0d0667b93ca6fad40523","Triage":"86880c3479d6acfc13c72328dc4e5fcb107b0e2d91b8a317d4a9c54b594bde5f","Design detail":"69880895d6f00e35a89411b7644e3938abafe2a4a2562442e1dc7f4a51d9d2d1","Work":"fe818aae715d3421393364b5a1ae6ca01bc690122299726087e1726d479c9ba9","Acceptance":"188bd6ff3011b771051ef914fe7bc925fee93f9fd846b935333e69ee7229f54d","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Restrict callback views to direct inputs

## Triage

components: yes | lib/src/core/checks.dart:1076 | Check forward references and expected type against decoded settings. Route invalid dynamic access through callback diagnostics.
state: yes | lib/src/core/checks.dart:1076 | Keep caller views isolated across runners, registrations, definitions and replay prefixes.
concurrency: no | lib/src/core/checks.dart:1076 | Read one immutable configuration per operation.
boundary: yes | lib/src/core/checks.dart:1076 | The current wrapper forwards arbitrary extension lookups.
volume: yes | lib/src/core/checks.dart:1076 | Use existing graph snapshots and preserve missing-actor observation. No new provider calls.
harm: yes | lib/src/core/checks.dart:1076 | Deny cross-owner, transitive and sibling reads in checks, replay, reads, fragment validation, descriptions and prime rules. Do not publish partial output or writes.

## Design detail

context: The current wrapper forwards arbitrary extension lookups.
decisions: Expose frozen values by owner, key and enclosing path. Never expose a sibling requirement, transitive input or private replay state.
interactions: Check forward references and expected type against decoded settings. Route invalid dynamic access through callback diagnostics.
state: Keep caller views isolated across runners, registrations, definitions and replay prefixes.
limits: Use existing graph snapshots and preserve missing-actor observation. No new provider calls.
verification: Run test/seam_module_views_test.dart and the relevant existing seam suites.

## Work

Limit public workflow access, including graph.workflow, to the owner and its direct unconditional and active registration inputs. Extend the callback type guard separately from locked tests.

## Acceptance

- Deny cross-owner, transitive and sibling reads in checks, replay, reads, fragment validation, descriptions and prime rules. Do not publish partial output or writes.
- Allow own and direct inputs including optional absence. Refuse missing required paths and wrong types with owner, path, rule, reason and repair. Preserve frozen values and forward references.
- Traverse exported module contracts and callback objects through static members, enum constants, constructors, accessors, inherited, generic and record types. Catch a hidden role constant but allow preview. Keep seam_import and its eleven-edge ceiling intact.

## Notes

None.
