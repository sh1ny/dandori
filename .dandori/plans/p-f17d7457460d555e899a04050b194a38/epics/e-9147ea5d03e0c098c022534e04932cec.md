---
format: 1
id: "e-9147ea5d03e0c098c022534e04932cec"
kind: "epic"
status: "done"
summary: "Trust committed evidence and keep CI meaningful during implementation"
parent: "p-f17d7457460d555e899a04050b194a38"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:32:04Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:48:57Z","section":"Notes"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T01:18:10Z","reason":"All four stories (s-2cd6930a, s-99c1de18, s-a246dfc4, s-fcdde74c) passed code review (dc7eba6) and 0-skip 3-OS CI run 50562816676 (https://github.com/sh1ny/dandori/actions/runs/50562816676)."}
seal: {"metadata":"840439c4884452a7c8f04f3cb8f4be92039e9e611648efe2d36799f300c2bf7d","structure":"623cae7dd38d8763f6729362fd58a4d747d71de8020a4533908e5a7e4ee98536","Outcome":"94f999dac899bf13f811c8aac7221452b1d378b68e32a9d6e5bdfe97619cd905","Acceptance":"80b45d5f492aaf1281a83610b0563c9314aa49868539bbdb6c5939a62114f4d4","Notes":"38e76a86980babeee51245b7662b7676c07eff4e4b030100a0764861415826e4"}
---
# Trust committed evidence and keep CI meaningful during implementation

## Outcome

Review and lock committed objects through one read-only source. Keep passing suites running while new red tests wait for their own tasks.

## Acceptance

- Enable skip selection first, then verify safe Git reads, dropped-suite retirement and runnable review examples.
- No loss of existing verdict, test proof, approval or closure checks. All three CI platforms report the checkout and exact omissions.

## Notes

Bootstrap — Enable store-based CI skips is the first story. Push breakdown alone, then push only later-story planner inputs as non-discoverable .dart.txt files under planner-inputs/ outside the shipped package. Astra commits the first story’s new test suites and current CLI lock locally only. Opus reviews the exact tests before Neon starts. Neon works here without pushing until the author upgrade is recorded and targeted tests are green. Push lock and implementation history together, never a red head. Gate all later locks on the first successful three-platform CI run with selection enabled. This publication gate is not a code dependency. For each later story copy reviewed bytes unchanged to new test paths in its own lock commit, compare Git blob IDs with planner inputs, remove staged inputs, lock against that very commit with explicit task IDs, verify manifest hashes and push both commits together. Never edit assertions to go green; take disputes to Astra and owner. No tag exclusions. Only surgical local tests; full and skill checks only on CI.

Earlier finished plans at the accepted base had no lock-tests events. No-policy units and justified empty sets add no claims. Keep old receipts replayable. Never infer ownership or silently exempt an unassigned nonempty lock, even on a finished plan: fail selection with a diagnostic and stop for supported migration. Assigned finished claims always run if present; never demand historic bytes or resurrect legitimately retired files.

For every later lock, include the exact reviewed planner-input commit SHA, original planner-inputs/ path and Git blob ID for each suite in red evidence alongside the observed failure. Compare that blob with the new test path at the lock commit so reviewers can reproduce the byte check even after the input is removed.

Before the read-contract story lands, guard the shallow-history window at lock time: refuse an unprovable root or missing parent instead of treating shallow history as introduction. CI selection itself needs no parents. The runner must actually enumerate regular *_test.dart paths recursively from the tested checkout’s test/ directory, reject links and aliases, and reconcile with the committed tree before selection. An injected list in a unit test does not verify that production walk: inspect it in bootstrap review and confirm nested suite coverage in CI.
