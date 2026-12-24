---
format: 2
id: "t-43f2b421d4c78fe4e8d000782096db31"
kind: "task"
status: "done"
summary: "Bind the six lock fields and validate shipped guard pairings"
parent: "s-59d31c8129db8301d7444070b1f85c41"
depends: []
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#patches","p-b231681eeca32feb60a5f7092b291df2#changes"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:19:06Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T00:08:43Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T00:29:41Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T00:42:21Z","reason":"Built in 6278d57. seam_lock_format passes 55 of 55 and test_lock_loader 3 of 3. CI run 51474462113 passed on Ubuntu and Windows; macOS was waiting for a runner. https://github.com/sh1ny/dandori/actions/runs/51474462113"}
complexity: "complex"
seal: {"metadata":"99e7e2a32ab6c9eb74b6b4a187fd2380b0986d68082ef448e9e2220f9f7e92c7","structure":"638ef693aae1a0712642510fa8cac8f22e0ff88c977212bf295d66a7ed70e15a","Triage":"ddd455b5300ab30beeac9665073b4541022246e480a95f32954487c130e35489","Design detail":"a716f54e8d7360a4526b9b51bf403519eeebbf364128eae129c340a53e7eb903","Work":"02170fbce039c25d93a180a967e52e65e11ee41618b30d9991ef890619353ada","Acceptance":"74ee14d32e2aea91e3fdd8920bfd1017d216cd2341510f604d3ca4e95a710f6e","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind the six lock fields and validate shipped guard pairings

## Triage

components: yes | lib/src/workflow_loader.dart:2106 | The loader must agree with the selected registry.
state: yes | lib/src/core/workflow.dart:838 | A setting belongs to one format version.
concurrency: no | lib/src/configuration.dart:125 | Patches compose before commands run.
boundary: yes | lib/src/workflow_loader.dart:3707 | Bad bindings must fail before providers.
volume: no | lib/src/core/checks.dart:560 | Only definitions are needed for validation.
harm: yes | lib/src/modules/default/shipped_modules.dart:380 | A reused spelling must not activate a shipped rule.

## Design detail

context: A core field currently reserves the name.
decisions: Use a closed format fragment and the existing module validator.
interactions: Bind through compose, disk, setup, sync and async paths.
state: Keep scoped values frozen and separate by owner and definition path.
limits: No new public hook, patch option or dependency.
verification: Run seam_lock_format and test_lock_loader with the scoped schema and disk fixtures.

## Work

Move decoding and pairing out of the loader into the selected default module. Supply one frozen format reader for all consumers. Coordinate removal of the last model slots with the next task so the story compiles throughout.
Run local binding validation, including internalWorkflowValidators, before resolveWorkflowSkills so a missing skill cannot mask a bad pairing in test_lock_loader case 2.

## Acceptance

- All compiler paths and registry validation enforce Design#modules across versions, including absent settings, duplicate manifest transitions, grant purpose and upgrade. Fail before provider work with located diagnostics. Preserve locked loader expectations.
- Ordinary patchable fields handle missing optional and required leaves, wrong and null scalars, and bad operations even before a later format removal. Refuse missing maps, unknown keys and wrong types at the right path. No patcher exception.
- An unrelated owner can reclaim the field and all guard names. Test unowned and duplicate fields, visible frozen data, undeclared reads, selection order and isolation. Document changed diagnostics and the formatId and binding required of Dart hosts.

## Notes

None.
