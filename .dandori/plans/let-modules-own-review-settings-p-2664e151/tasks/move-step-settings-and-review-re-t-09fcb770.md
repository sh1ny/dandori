---
format: 2
id: "t-09fcb770e8dd69601d0608fc84f9ea06"
kind: "task"
status: "done"
summary: "Move step settings, readers and verdict fallback while preserving review state."
assignee: "sh1ny"
parent: "s-75a504d9c81137969d1fd9f18a5b8f12"
depends: ["t-19a1b1699778fae30fd7a598b5a64953"]
design: ["p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#hosts","p-2664e1516242c8c1aabd54672b412906#errors","p-2664e1516242c8c1aabd54672b412906#state","p-2664e1516242c8c1aabd54672b412906#interactions","p-2664e1516242c8c1aabd54672b412906#changes","p-2664e1516242c8c1aabd54672b412906#decisions","p-2664e1516242c8c1aabd54672b412906#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:09:07Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T21:13:24Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T21:28:14Z","reason":"Pushed as 0642cdf. seam_review_steps 62/0, seam_review_hosts 15/0, seam_review_history 8/0 and seam_review_lists 40/0 pass locally. CI run 51669268712 passed on Ubuntu and Windows; macOS was still waiting for a machine."}
complexity: "complex"
seal: {"metadata":"ada2d2fb18acb6c133dd367c53566576a8480d47ac366e267eba714dced61327","structure":"0c95ee7f323b4749ab81b169e7201a4b4b3d62cd63998af3e2d583775b9041cc","Triage":"5c19ccc784fa2fa5c970313a29102395e4ebf4a36dcbc716e6e3a85284f25c77","Design detail":"e8b8cd32ef1a8345a2c28861f7d59b7a08cd1b3072e12459ff36b88a1c452f27","Work":"4d00397328815d8ba621ec941b7380c32fb43a93e40209425286053287aa675e","Acceptance":"73ce59eb1a2e6003416c3f9a81da3d7797e71bc3120f04203293c39ca3e5e4e3","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Move step settings and review readers together

## Triage

components: yes | lib/src/workflow_loader.dart:2716 | Loading, patching and review share settings.
state: yes | lib/src/code_review.dart:785 | A pin outlives the source workflow.
concurrency: no | lib/src/workflow_patches.dart:92 | No new writes.
boundary: yes | lib/src/core/workflow.dart:762 | Dart overrides can bypass YAML.
volume: yes | lib/src/discovery.dart:1125 | Display must not recheck history.
harm: yes | lib/src/modules/default/review_config.dart:296 | An omitted attachment weakens review.

## Design detail

context: Start code only after the list story is reviewed and finished.
decisions: Use two typed patchable fields and an editable choices list. Leave raises until the next task.
interactions: Migrate all readers, copies and imports together. Keep the host const adapter outside core.
state: Check current submission inputs but honor pinned roster, ranks, limits and release.
limits: Keep existing lookup quirks and callback surfaces. No routing changes.
verification: Compare captures, Dart and YAML faults, cycle and verdict cases and reopened submissions.

## Work

Deliver the non-raise parts of Design#modules, #hosts, #errors, #state and #changes. Remove choices from the append table and displaced step and verdict API from core. Document host migration.

## Acceptance

- Enforce selected ownership, unrelated reuse, ordered frozen values, absence and authorized reads across versions. Apply typed insert, repair and immediate refusal rules. Keep list semantics.
- Validate supplied YAML and Dart settings, nulls, overrides, targets and policy in order before providers. Use review.unknown_step for settings missing from Workflow.steps. Preserve value-first errors and default.yaml:94: context.
- Keep old reader casts, fallback and override behavior, const verdicts, selections, pin bytes, carry-over, replay, current and legacy releases and Design#interactions guidance and work counts. No model or callback leak.

## Notes

None.
