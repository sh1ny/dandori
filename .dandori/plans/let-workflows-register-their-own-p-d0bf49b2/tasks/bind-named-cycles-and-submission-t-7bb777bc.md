---
format: 2
id: "t-7bb777bc4ab4bc2d66c8299da114603f"
kind: "task"
status: "done"
summary: "Bind named cycles and submission evidence"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:24Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:42Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:38:46Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T04:16:33Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T04:55:45Z","reason":"Bound named cycles, step round limits, and reviewCycleSubmit/reviewCycleVerdict through the shipped cycles module; PR review 6453065801 addressed at 040f17c and CI run 50972473299 passed on ubuntu, windows, and macOS."}
complexity: "complex"
seal: {"metadata":"cf60e0278a8b22646df93f8e7df2cc93a1d9568741f20fe46bb68e758cfbb7fc","structure":"f22bc780bfb80c71e5a741b300f664725502ac936b471f5dec15e24c60d9cb4e","Triage":"12d9ef8b4eb3cccd3f0df5ed4f0523fd629cdc036caa38feaaba0274c020d962","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"fc563c7a208ca27dc2860e2e0efb732357c3ca2692413b76df8750ce8247b933","Acceptance":"0c2966657f590f63526e504804f212f013d059ad128341ed89e89212ccfae531","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
- Do not start until t-1b03773a5da8650bc31219e07bd3f261 and t-312e5b3e2a27e015c47c9b64997b5154 are done. Declare cycle and roundLimit on step and rounds and legacyRounds on reviewCycles entries. Remove all four special cases from workflow_patches.dart when their declarations take ownership. No cycle names, defaults, evidence exceptions or review-specific patch paths remain in generic code.
- Ship an independently selectable cycles module in the v1 profile alongside default. Share one decoder across custom, plan and code cycles. Accept an open map of declared IDs with closed entries. Never require a reviewer or release for a cycle alone. Fail at load on missing dependencies or explicit cycle references required by a binding, even for custom v1 with omitted modules.
- Validate every supplied value and reference, even if overridden. Reject a step override without a cycle. The effective limit is a positive integer: prefer step roundLimit to cycle rounds. Require positive legacyRounds on referenced cycles.
- The default transition binds structured cyclePolicy evidence to a submit check and cycle-bearing step. Write cyclePolicy.roundLimit only at first plan submission; retain the independent code report.policy.roundLimit and release target. Never replace pins after withdrawal, restart or settings changes.
- Unpinned first submissions use legacyRounds, never current overrides. Read over-budget legacy histories without migration, refuse another over-budget submission and allow the final pass. Keep submit preparation and replay on the same registrations.

## Notes

None.
