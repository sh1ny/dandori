---
format: 2
id: "t-bdb5b82644851d1366449f6e6126a639"
kind: "task"
status: "done"
summary: "Revalidate the whole project after external work"
parent: "s-598952bc9740a7442bac40a987d1432e"
depends: ["t-39313324cb34e671c3bd3fbecb326e50"]
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules","p-a4006ff9ce317028e70d65366aa7c545#sources"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:12:49Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:37:46Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:38:44Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:48:56Z","reason":"Bound GuardedCommitSession at DandoriEngine.run entry, removed writable Store handles from write dispatch, and routed staged create and transition paths through GuardedStage. CI run https://github.com/sh1ny/dandori/actions/runs/50626861225 passed on windows-latest, macos-latest and ubuntu-latest."}
complexity: "complex"
seal: {"metadata":"f581bfdeaebe49b1c858258d173ef2b93c8117bc16e62fe5fa44e499572bfd6c","structure":"cdca11a053291edd00f2b27beb4a388cbcb83740cb8827c0f9d4c667487c6d36","Triage":"35cab56486cb244731b4302b69a3d83482f8f47cdf4e3ea1129d912ae855b789","Design detail":"722db0871ac8269ad1b06d471ff4636f6e99e54cb02ebe6795094d4c89173d70","Work":"1e38ad067691d082bc82749a9a70ecba19157e73879a3c19db37676e2b37ca86","Acceptance":"83ec95baa41431d995a8e732f6921c03bf7a7e85dcb5cf79c3f9833a12d75c1c","Notes":"0413afe8b5d1107b7655cf65e5af6fe43fd5e4b1cff72ad9d730e88f0304cc04"}
---
# Revalidate the whole project after external work

## Triage

components: yes | lib/src/engine.dart:3654 | Providers and store share a decision.
state: yes | lib/src/engine.dart:3654 | Evidence binds one candidate.
concurrency: yes | lib/src/engine.dart:3654 | Prompts allow intervening writers.
boundary: yes | lib/src/engine.dart:3654 | Plugins supply external answers.
volume: yes | lib/src/engine.dart:3654 | Every ID participates in comparison.
harm: yes | lib/src/engine.dart:3654 | Stale approval can release wrong work.

## Design detail

context: p-a4006ff9ce317028e70d65366aa7c545#context
decisions: p-a4006ff9ce317028e70d65366aa7c545#decisions
interactions: p-a4006ff9ce317028e70d65366aa7c545#interactions
state: p-a4006ff9ce317028e70d65366aa7c545#state
limits: p-a4006ff9ce317028e70d65366aa7c545#limits
verification: p-a4006ff9ce317028e70d65366aa7c545#verification

## Work

Move staged create and transition paths to the same guard. In this task bind the guard at production entry and remove the last independent writable handle from dispatch, so existing staged routes remain operational throughout the direct-path change. Coordinate selectTransitionEdge and _prepareReleaseIfNeeded with PR #11, without changing verdict or comparison logic. Complete the shipped action and kind matrix including approval, Git checks, custom workflows and release paths.

## Acceptance

- Capture an immutable post-repair fingerprint only across lock gaps. Any ID, revision or ordered changed-section drift refuses; row order alone passes. Configuration drift wins over snapshot drift.
- Run handlers, preparation, providers and prompts unlocked once. Refusal never retries them; a new invocation must obtain new approval. Keep typed resolution and checkout rechecks.
- Preserve selected status, approval evidence, extra data, previews and child generation. No repair on reentry. All staged writes cross the same guarded view.

## Notes

Baseline: test/guard_staged_test.dart. Keep locked inputs unchanged.
