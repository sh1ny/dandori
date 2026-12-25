---
format: 2
id: "t-9f50a5111d30c9ac4cd6108253611a25"
kind: "task"
status: "done"
summary: "Load the proposal threshold from its format owner"
parent: "s-0b5fb6ca5166df8b4489c8f3f50a1567"
depends: []
design: ["p-f7ca24966485a4e2ff8e4191f41e290e#context","p-f7ca24966485a4e2ff8e4191f41e290e#decisions","p-f7ca24966485a4e2ff8e4191f41e290e#modules","p-f7ca24966485a4e2ff8e4191f41e290e#interactions","p-f7ca24966485a4e2ff8e4191f41e290e#state","p-f7ca24966485a4e2ff8e4191f41e290e#recovery","p-f7ca24966485a4e2ff8e4191f41e290e#changes","p-f7ca24966485a4e2ff8e4191f41e290e#split","p-f7ca24966485a4e2ff8e4191f41e290e#limits","p-f7ca24966485a4e2ff8e4191f41e290e#recheck","p-f7ca24966485a4e2ff8e4191f41e290e#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T04:00:40Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T04:49:52Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T05:18:46Z","reason":"Built in b110639 and e100524. seam_proposal_format passes 49 of 49 and proposal_policy_extra 3 of 3. CI run 51514266632 passed on Windows, macOS and Linux. https://github.com/sh1ny/dandori/actions/runs/51514266632"}
complexity: "complex"
seal: {"metadata":"6131e059e30e81d72444dea24403ac2f748564b5e46bf05e2b897b485d34866a","structure":"c00f56081401bb1f724c167147d1cdcb327593b2cee11814d6b615b193d45b3f","Triage":"5ad7da22d02a7fe6ff1c4ea7832cdcdc7013a28fcd623ed86331a22efb89c90b","Design detail":"0f93b3aa474db3e009da388a92caad7de99f1a46c0a1eaab1866ae9c11271666","Work":"0277065e97f05ed03cec75d17096afd1a21dd0f11503d15da1a021437f302715","Acceptance":"c7f0beb36883a243f5a2b26fd7fcf9c1bf02bf0286a3db6e3c4516bec2797208","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Load the proposal threshold from its format owner

## Triage

components: yes | lib/src/workflow_loader.dart:2484 | Compilation and submission must agree.
state: yes | lib/src/core/workflow.dart:639 | Two versions can have different minima.
concurrency: no | lib/src/workflow_patches.dart:328 | Patches compose before binding.
boundary: yes | lib/src/modules/default/shipped_modules.dart:251 | Other modules may reuse the key.
volume: no | lib/src/core/workflow.dart:903 | Walk format definitions only.
harm: yes | lib/src/modules/default/plan_review_verdict.dart:1652 | A wrong rank skips approval.

## Design detail

context: Core reserves acceptanceMinimum.
decisions: Bind the optional patchable scalar and validate supplied levels before providers.
interactions: Use the resolved version on every load and submit path.
state: Keep the old fold and recovery unchanged.
limits: No patch exception, pairing rule or new public phase.
verification: Run seam_proposal_format and existing proposal and release fixtures.

## Work

Implement Design#modules. Remove the model slots and loader copies. Document threshold changes and Dart construction.

## Acceptance

- Omitted, empty, reversed and custom selections respect ownership, callback access and isolation. No threshold in core or public contracts.
- All versions, including nonprimary Dart settings, reject bad supplied levels before providers. Preserve paths, codes and repairs. Missing remains legal until needed.
- Apply ordinary set rules through Dart, disk and setup, including insertion, scalar repair and invalid intermediate operations. Preserve old pins, ordered source hashes and threshold outcomes.

## Notes

None.
