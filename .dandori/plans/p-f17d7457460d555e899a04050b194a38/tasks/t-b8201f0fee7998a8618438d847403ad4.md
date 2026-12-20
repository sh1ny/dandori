---
format: 2
id: "t-b8201f0fee7998a8618438d847403ad4"
kind: "task"
status: "done"
summary: "Seal test ownership and introduction at lock time"
parent: "s-2cd6930a22a65680d55a0a47491a632b"
depends: []
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#selection","p-f17d7457460d555e899a04050b194a38#reader"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:32:26Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T23:58:36Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:21:51Z","reason":"Landed in d3edfd0..e692051; 3-OS CI run 50558525010 (https://github.com/sh1ny/dandori/actions/runs/50558525010) passed on ubuntu-latest, macos-latest, and windows-latest, and all 5 bootstrap suites passed locally."}
complexity: "complex"
seal: {"metadata":"837b02ed2c92db2165b56d45fbbf6a29f58b4b8eff0ab6d6cce8840f38558f5c","structure":"f654c9d3d08fb15ebfa03d56288386ff012ce831d19cd2e44b113271faff27e9","Triage":"61dd27db44a704eadfd0e1a5d5d8c5c593463d64f838ac4f09aec9284e846864","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"e4b3903c3e4043cdafb545f5a070dda25048f4efb60d46a50b03c48a329d7e99","Acceptance":"576c3c2568eaee1a9adb9b050d3c1847fe6b896b9c3c3080f99742177daf4933","Notes":"ff2820c189b478615d90cc057aa2613143bfdf751e02103274bd0da2d20480fb"}
---
# Seal test ownership and introduction at lock time

## Triage

components: yes | lib/src/test_lock.dart:367 | Graph and replay share file associations.
state: yes | lib/src/test_lock.dart:367 | The digest covers new fields.
concurrency: yes | lib/src/test_lock.dart:367 | HEAD can move during parent reads.
boundary: yes | lib/src/test_lock.dart:367 | Planner JSON crosses the CLI.
volume: yes | lib/src/test_lock.dart:367 | Read each parent tree once.
harm: yes | lib/src/test_lock.dart:367 | An incorrect flag suppresses old tests.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Extend lock-tests for stories and changes, validate task membership on write and graph replay, and seal introduced from all parent trees. Keep associations through grants and later children. Use the existing ComparisonSource; refuse unprovable shallow roots even before the full reader port. Update breakdown guidance, binding, pin and bundle.

## Acceptance

- Only direct child IDs may be supplied. Bind a sole child now, never later. Preserve empty and unit-only locks and old digests.
- New paths must arrive in the lock commit itself. Lock output and guidance explain this, identify always-run paths and forbid moving old cases into new suites. A path in any parent or case alias is not introduced.
- Reject forged flags, missing parent evidence and malformed references without writing. Preserve Git-outside-lock and HEAD rechecks.

## Notes

Astra baseline: test/git_lock_binding_test.dart. Local-only bootstrap lock: no individual pushes. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
