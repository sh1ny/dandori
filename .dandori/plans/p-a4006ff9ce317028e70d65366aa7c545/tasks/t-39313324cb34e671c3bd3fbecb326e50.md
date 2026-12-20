---
format: 2
id: "t-39313324cb34e671c3bd3fbecb326e50"
kind: "task"
status: "done"
summary: "Give the guard sole publication authority"
parent: "s-598952bc9740a7442bac40a987d1432e"
depends: []
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:12:47Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:37:31Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:21:48Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:38:29Z","reason":"Implemented GuardedCommit and guardedCommands seam and moved immediate create, replace, import and synchronous transitions behind the guard. CI run https://github.com/sh1ny/dandori/actions/runs/50625805335 passed on macos-latest, ubuntu-latest and windows-latest."}
complexity: "complex"
seal: {"metadata":"d3c39713e2ed5b8153ec3ddef8a4950d4f37b21b31d7c79db98047f237dd06bc","structure":"821f0de926fe905bc40104524e1096c871f55c59c33f84a62e5755b4b4d98d70","Triage":"07c123522ef543c333602b2dbdbbac14e76ef661615f7ae6c5fc929fe53c002b","Design detail":"722db0871ac8269ad1b06d471ff4636f6e99e54cb02ebe6795094d4c89173d70","Work":"7bab81c762ab2132a05f8db0f75fb23de41b3c5fb2b825d4d8b88ec0fa8c03ad","Acceptance":"750b8c028a168f5b9fa49486e0f807aaf88832be11e88ada8b9d1f6eb88685e5","Notes":"c9a54783b6d20e5d0e3acf33f45dac8351859a43d02b84cec05f78c3656e0016"}
---
# Give the guard sole publication authority

## Triage

components: yes | lib/src/engine.dart:1777 | Engine and storage share publication.
state: yes | lib/src/engine.dart:1777 | Creation and edits persist history.
concurrency: yes | lib/src/engine.dart:1777 | Another caller can edit the target.
boundary: yes | lib/src/engine.dart:1777 | CLI and embedded results must agree.
volume: yes | lib/src/engine.dart:1777 | Avoid cloning the entire project twice.
harm: yes | lib/src/engine.dart:1777 | An unguarded write can lose work.

## Design detail

context: p-a4006ff9ce317028e70d65366aa7c545#context
decisions: p-a4006ff9ce317028e70d65366aa7c545#decisions
interactions: p-a4006ff9ce317028e70d65366aa7c545#interactions
state: p-a4006ff9ce317028e70d65366aa7c545#state
limits: p-a4006ff9ce317028e70d65366aa7c545#limits
verification: p-a4006ff9ce317028e70d65366aa7c545#verification

## Work

Introduce the internal guarded operation in lib/src/guarded_commit.dart and the split-view construction seam used by the baseline. Move immediate create, replace, import and synchronous transitions to it. Keep raw Store callers compatible. Until t-bdb5b82644851d1366449f6e6126a639 lands, staged paths stay on their current route behind the seam so existing staged commands retain their writable handle. That task binds the guard at production entry and removes the old writable handle together with staged cutover. This task must leave existing staged suites passing.

## Acceptance

- Run the direct command matrix and negative controls. Direct writes through the read view fail; guarded writes save exactly the validated IDs, revisions and outputs. Import tolerates only its edited target.
- Validate the projected graph and ordered configuration names and byte digests before publication. Refuse read failure or drift. Dry runs, invalid candidates, stale revisions and collisions leave no command writes.
- Use one exclusion interval without a redundant comparison; preserve parent hints, notes, warnings and JSON/plain diagnostics.

## Notes

Baseline: test/guard_direct_test.dart. Keep locked inputs unchanged.
