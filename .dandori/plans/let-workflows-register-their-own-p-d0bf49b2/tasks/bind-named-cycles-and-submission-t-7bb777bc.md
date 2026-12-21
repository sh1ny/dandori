---
format: 2
id: "t-7bb777bc4ab4bc2d66c8299da114603f"
kind: "task"
status: "open"
summary: "Bind named cycles and submission evidence"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:24Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:42Z","section":"Acceptance"}
complexity: "complex"
seal: {"metadata":"4fd2602bc9e79fc1d8d167a5eca14cafde49f739d458fbe032817f835f3fd478","structure":"f22bc780bfb80c71e5a741b300f664725502ac936b471f5dec15e24c60d9cb4e","Triage":"12d9ef8b4eb3cccd3f0df5ed4f0523fd629cdc036caa38feaaba0274c020d962","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"fc563c7a208ca27dc2860e2e0efb732357c3ca2692413b76df8750ce8247b933","Acceptance":"8c78ec62a089b67ab355cc034716acb932aff2ff2a0f96070b95a84044d90c04","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind named cycles and submission evidence

## Triage

components: yes | lib/src/workflow_loader.dart:2559 | Move reviewCycles, cycle and roundLimit into selectable cycle declarations. Translate the merged source and target requirements and optional structured field check into bound validation.
state: yes | lib/src/workflow_loader.dart:2559 | Preserve event positions and resulting locks.
concurrency: no | lib/src/workflow_loader.dart:2559 | Read one immutable view without starting another writer.
boundary: yes | lib/src/workflow_loader.dart:2559 | A standalone custom cycle needs no reviewer. Missing bindings fail. The first submission pins one limit and replay preserves unpinned legacy budgets.
volume: no | lib/src/workflow_loader.dart:2559 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/workflow_loader.dart:2559 | Inconsistent replay could authorize an invalid pass.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Move reviewCycles, cycle and roundLimit into selectable cycle declarations. Translate the merged source and target requirements and optional structured field check into bound validation.

## Acceptance

- A standalone custom cycle needs no reviewer. Missing bindings fail. The first submission pins one limit and replay preserves unpinned legacy budgets.
- Move Workflow.reviewCycles and step cycle and roundLimit into module extension slots. Callback views expose neither those settings nor pass metadata.

## Notes

None.
