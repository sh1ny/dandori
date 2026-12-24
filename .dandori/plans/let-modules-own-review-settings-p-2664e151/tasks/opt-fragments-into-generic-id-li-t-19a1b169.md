---
format: 2
id: "t-19a1b1699778fae30fd7a598b5a64953"
kind: "task"
status: "done"
summary: "Apply generic patches to declared lists and report nested reviewer errors."
assignee: "sh1ny"
parent: "s-353681d04a9a77658a2c288579602d01"
depends: []
design: ["p-2664e1516242c8c1aabd54672b412906#decisions","p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#errors","p-2664e1516242c8c1aabd54672b412906#changes","p-2664e1516242c8c1aabd54672b412906#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:09:03Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T19:15:19Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T19:42:41Z","reason":"seam_review_lists_test 40/40 and review_config_extra_test 6/6 at 248aebb; generated comparison of 31884 workflows found only planned differences; replay of 1228 prefixes identical; CI 51654142113 green on Ubuntu and Windows, macOS queued."}
complexity: "complex"
seal: {"metadata":"d614ebb07028235fa06c072cc61ed0fe46f67706807139ee88e118b158f82cd4","structure":"30bdf14766ee4843245e2ffc17b83ec5dbeae1dfacf63e6ac43bf328886c2d39","Triage":"a5a7d6b80b431b74384ab07d55c67cb5b915b832f574be41f773ffca63385e98","Design detail":"a5b60a8cb8375a1ced20bd853983d88dad568aa64289259b2cc9e92996eeeaf0","Work":"8d8bfd4c8447e86b06da8567d4b42a69d09e73556d7548d67b541751dfd6f4d1","Acceptance":"6ef0342d3514a79b6a605f78eeb6b3a384a7fc3b87fbc0dbd420e5e532304ebe","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Opt fragments into generic ID list patches

## Triage

components: yes | lib/src/workflow_patches.dart:300 | Composition and decoding must agree.
state: no | lib/src/workflow_patches.dart:92 | A failed layer discards the private copy.
concurrency: no | lib/src/workflow_patches.dart:92 | No publication change.
boundary: yes | lib/src/modules/default/review_config.dart:27 | An owner controls nested edits.
volume: yes | lib/src/workflow_patches.dart:401 | Keep traversal and layer order.
harm: yes | lib/src/modules/default/review_config.dart:296 | An edit can drop a reviewer.

## Design detail

context: Capture main before edits. Keep choices and raiseRules working until their moves.
decisions: Use one fragment bool and the existing generic switch.
interactions: Share the selected index across all load paths. Keep unselected fragments closed.
state: Decode only the final document. Keep input nodes and hashes intact.
limits: No path schema, callback or new dependency.
verification: Exercise generic and shipped lists, disk settings, review policy and source lines.

## Work

Implement Design#decisions. Move reviewers off workflowFields. Remove only reviewers and attachments from the append table. Document opt-in, legacy and unindexed behavior.

## Acceptance

- Default false preserves isolation. Refuse incompatible declarations. Selected modules can reuse either name. No append by those names alone, including legacy, unrelated, raw and unindexed paths.
- Skip only the append-name test. Keep set, remove, omitted lists, nested and temporary edits, repairs, order, IDs, types, atomic failure and hashes. Drop the whole reviewers scalar shortcut.
- Preserve reviewer shape, order and checks. Diagnose surviving errors at the offending value before the definition, including nested patches and duplicate and missing entries. Keep default.yaml:94: including the trailing colon in reference context.

## Notes

None.
