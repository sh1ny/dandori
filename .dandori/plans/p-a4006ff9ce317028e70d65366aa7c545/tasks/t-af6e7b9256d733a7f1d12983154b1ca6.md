---
format: 2
id: "t-af6e7b9256d733a7f1d12983154b1ca6"
kind: "task"
status: "done"
summary: "Reconcile eligible families before command decisions"
parent: "s-1ea78aefa7b5ac86963fc90191975418"
depends: ["t-39313324cb34e671c3bd3fbecb326e50","t-e2b2afada0dcd3c4604c4702cc9de344"]
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules","p-a4006ff9ce317028e70d65366aa7c545#scope","p-a4006ff9ce317028e70d65366aa7c545#sources"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:13:32Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:37:49Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:45:50Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:51:42Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:56:54Z","reason":"Scoped release repair failures to their owning root, isolated edited pending roots with release.edited_root, and included reserved missing IDs in global prefix resolution and ID allocation. CI run https://github.com/sh1ny/dandori/actions/runs/50633695026 passed on macos-latest, ubuntu-latest and windows-latest."}
complexity: "complex"
seal: {"metadata":"b88d1c3b558fbcb23bfc72e24eca55b8c9b8801d25ecfd08d07a3bc013d6a795","structure":"e69f679d7b24ff783ec4eb2c24c2343d0280743062ee03ff4823c9062f8f0e30","Triage":"df212c5ed62aa4f256a9aa811791be6d8918d35eb8dace892a4d575886609114","Design detail":"722db0871ac8269ad1b06d471ff4636f6e99e54cb02ebe6795094d4c89173d70","Work":"6270ee2a80b5da442e12a8fa53493797307997814897fb3258f020902a853872","Acceptance":"cd43740aa45b41b3d739e3551b23dafa47075b9fc7bdbd4a782c391d4192cee7","Notes":"76ea6ac843ed2fd688e68c80bbde65fb943ca4c4201515983e8818240caca24f"}
---
# Reconcile eligible families before command decisions

## Triage

components: yes | lib/src/engine.dart:4374 | Four entrances must agree.
state: yes | lib/src/engine.dart:4374 | Earlier repair survives later refusal.
concurrency: yes | lib/src/engine.dart:4374 | Membership may change before a prompt.
boundary: yes | lib/src/engine.dart:4374 | Import receives unsealed edits.
volume: yes | lib/src/engine.dart:4374 | Preflight several roots without per-child reloads.
harm: yes | lib/src/engine.dart:4374 | Skipping a missing task can allow premature completion.

## Design detail

context: p-a4006ff9ce317028e70d65366aa7c545#context
decisions: p-a4006ff9ce317028e70d65366aa7c545#decisions
interactions: p-a4006ff9ce317028e70d65366aa7c545#interactions
state: p-a4006ff9ce317028e70d65366aa7c545#state
limits: p-a4006ff9ce317028e70d65366aa7c545#limits
verification: p-a4006ff9ce317028e70d65366aa7c545#verification

## Work

Own repair preflight once for live create, replace, import and transition. Validate projected groups, preserve reserved IDs and re-resolve prefixes. Keep repair diagnostics separate from global failures across all validation passes.

Route the production ID generator through the nextId seam for both manual creates and generated release children. Tests may substitute the candidate source only. Use the same allocation loop and occupied and reserved ID checks in production and tests; do not introduce a second, test-only allocation path.

## Acceptance

- Drift prevents repair writes. Rebuild before deciding, retaining completed repairs after refusal. Dry runs and reads leave prefixes untouched and report pending work appropriately.
- An unrepairable group blocks its root, present and absent children and new child creation, not independent writes or valid neighbors. Warn on skipped groups. Preserve global integrity, membership and dependencies.
- Reject edited pending-root import before any writes. After restoring and repairing, enforce ordinary edit permissions: open changes still reject import with states.import; reapply Notes through replace. A draft plan with permitted edits still imports alongside a repair.
- Resolve reserved missing IDs even by unique short prefix; reject ambiguous prefixes and conflicting ownership. Neither manual creation nor generated child allocation may take a reserved ID.

## Notes

Baseline: test/guard_scope_test.dart. Keep locked inputs unchanged.
