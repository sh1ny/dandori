---
format: 2
id: "t-049be3470362a7cf55d70ec84dc796dd"
kind: "task"
status: "done"
summary: "Bind the generation target and receipt rule"
parent: "s-4a22569fc4609a62477f5974486a4af0"
depends: ["t-63d91d5b754230e9650a08e7d506da61"]
design: ["p-a732f2166ec53a5d400c230b04f2ad39#context","p-a732f2166ec53a5d400c230b04f2ad39#decisions","p-a732f2166ec53a5d400c230b04f2ad39#modules","p-a732f2166ec53a5d400c230b04f2ad39#interactions","p-a732f2166ec53a5d400c230b04f2ad39#state","p-a732f2166ec53a5d400c230b04f2ad39#changes","p-a732f2166ec53a5d400c230b04f2ad39#locks","p-a732f2166ec53a5d400c230b04f2ad39#limits","p-a732f2166ec53a5d400c230b04f2ad39#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:07:51Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T15:48:00Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T15:57:00Z","reason":"Commit f9b892e. seam_release_target_test.dart passes 26 of 26 and seam_release_limits_test.dart 36 of 36. CI run 51809906824 passes on Ubuntu and Windows. Its macOS job is still waiting for a runner."}
complexity: "complex"
seal: {"metadata":"a176af9503da89ea3111373cad67ab302f8391d60f7f1b9980869555d8156e92","structure":"b3935c9cf683a004da92b308a26d2f333cf3babbcf12a92403b5cde72fb1bf88","Triage":"e2c2ae9c820e2232ab0d9b0785b54fa6c1eefb81f651389555fa971af3339c3d","Design detail":"54d3cb7367ce4593dfbb3261d646ad599bd08240bd89a527cd8d6545da019d5b","Work":"a6f173a79b7f2ea720c6baa2a635dac955ce61a10c67877db0c8205be58056e1","Acceptance":"d4af25ec9c9d8a44d3728b96b44f307b5f483d4026eba92b82eddb446459e8e3","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind the generation target and receipt rule

## Triage

components: yes | lib/src/core/checks.dart:432 | Registration reaches both readers and writers.
state: yes | lib/src/integrity.dart:574 | The event key must survive replay.
concurrency: no | lib/src/graph.dart:697 | Binding lookup is local.
boundary: yes | lib/src/workflow_loader.dart:2595 | Target validation crosses formats.
volume: no | lib/src/core/workflow.dart:791 | Resolve the exact version directly.
harm: yes | lib/src/release.dart:473 | A missing target strands recovery.

## Design detail

context: p-a732f2166ec53a5d400c230b04f2ad39#context
decisions: p-a732f2166ec53a5d400c230b04f2ad39#decisions
interactions: p-a732f2166ec53a5d400c230b04f2ad39#interactions
state: p-a732f2166ec53a5d400c230b04f2ad39#state
limits: p-a732f2166ec53a5d400c230b04f2ad39#limits
verification: p-a732f2166ec53a5d400c230b04f2ad39#verification

## Work

Move generatedChildKind and generatedChildFormat to the same module. Use ChildProduction for the exact target and live and replay predicate. Adapt current production, graph, manual-create, hints and recovery to the binding without moving C4. Preserve engine counting and the import guard until the final task.

## Acceptance

- Both keys follow the same ownership, patches, host and diagnostic rules as bounds. Keep existing load refusals and allow incomplete mappings. Document target changes per Design#changes 1-3 and 6.
- A custom target works with release. Live and replay use the same recorded destination including restore. Keep existing approvals, old evidence, graph order, hints and repair. No core setting or literal event exception remains.

## Notes

None.
