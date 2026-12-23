---
format: 2
id: "t-52172b3d79077f6b0d52898d6d33d3a6"
kind: "task"
status: "done"
summary: "Resolve read membership and write identities through host composition, compilation and workflow copies. Document role syntax in the workflow guide."
parent: "s-d71964872f140933aed29143750f4df3"
depends: []
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#verification","p-fc48af457dd80ae8e80a065fa42f4231#imports","p-fc48af457dd80ae8e80a065fa42f4231#recheck"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:25Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T02:11:23Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T02:53:41Z","reason":"test/seam_role_binding_test.dart passes 25 of 25. CI passed on all three systems at 032df06 (run 51226497943). The wording fix 8cd1165 passed on Ubuntu and Windows (run 51229597267). GitHub had no macOS runner for that run."}
complexity: "complex"
seal: {"metadata":"9c245e4f548672f41940b3d983a6517ae6e765ef8a200c38cad5fd93c5c51151","structure":"39d3d668675361df6354db1f51b5a76af73d0cc640baa82614512baac5a8917e","Triage":"f108d7abc7b86fd1eb94ac346aa5b78fca26a78bee4b43a776b2a24f480a52ba","Design detail":"3d4773612d1d077c2443246f54eb7e849d245a7c9cdf55cc54c2cb53f5109062","Work":"56a7e29a5c45edda54baa35daebc387da8654dd837c4ab1800f94346d0df0120","Acceptance":"a4264e0e762bd15d819deb45d5b2275a1258172bd73bea19a4e4593729b8330f","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Compile immutable role declarations at the host boundary

## Triage

components: yes | lib/src/workflow_loader.dart:996 | Keep workflow_loader.dart in place. Direct composed documents, disk, live and setup must agree before providers.
state: yes | lib/src/workflow_loader.dart:996 | Keep role IDs, identity and presentation across skills and read-command copies. Never mutate policy bytes.
concurrency: no | lib/src/workflow_loader.dart:996 | Read one immutable configuration per operation.
boundary: yes | lib/src/workflow_loader.dart:996 | Bare read IDs cannot describe write authority.
volume: yes | lib/src/workflow_loader.dart:996 | Count the 53 KB model move against 130 KB handwritten. Bind once per runner.
harm: yes | lib/src/workflow_loader.dart:996 | Reject duplicates, unknown keys, IDs and identities, bare-only writes, undeclared reads and every legacy remap. A bare legacy read name grants no new writes.

## Design detail

context: Bare read IDs cannot describe write authority.
decisions: composeEffectiveWorkflow supplies seven legacy bindings, even with no modules. Move the model to src/core/workflow.dart, leaving src/workflow.dart as the const host entry.
interactions: Keep workflow_loader.dart in place. Direct composed documents, disk, live and setup must agree before providers.
state: Keep role IDs, identity and presentation across skills and read-command copies. Never mutate policy bytes.
limits: Count the 53 KB model move against 130 KB handwritten. Bind once per runner.
verification: Run test/seam_role_binding_test.dart and the relevant existing seam suites.

## Work

Resolve read membership and write identities through host composition, compilation and workflow copies. Document role syntax in the workflow guide.

## Acceptance

- Reject duplicates, unknown keys, IDs and identities, bare-only writes, undeclared reads and every legacy remap. A bare legacy read name grants no new writes.
- Accept all six mappings, mixed bare reads, omitted and empty selection, existing camel-case and const callers. Keep shipped read defaults. No default role vocabulary in core.
- workflow_patches.dart rejects set on roles[id=editor].identity and remove on roles[id=editor]. Resolve patched actor references on the effective document.
- Keep interleaved hosts independent, preserve source digests and pass disk_workflow, seam_binding, custom_workflow and workflow_help.

## Notes

None.
