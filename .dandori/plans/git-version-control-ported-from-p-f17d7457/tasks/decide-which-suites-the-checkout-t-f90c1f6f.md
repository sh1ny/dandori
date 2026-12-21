---
format: 2
id: "t-f90c1f6fc9d78070a2d803c725f9a16c"
kind: "task"
status: "done"
summary: "Decide which suites the checkout must run"
parent: "s-2cd6930a22a65680d55a0a47491a632b"
depends: ["t-b8201f0fee7998a8618438d847403ad4"]
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#selection"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:32:56Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:22:08Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:22:10Z","reason":"Landed in d3edfd0..e692051; 3-OS CI run 50558525010 (https://github.com/sh1ny/dandori/actions/runs/50558525010) passed on ubuntu-latest, macos-latest, and windows-latest, and all 5 bootstrap suites passed locally."}
complexity: "complex"
seal: {"metadata":"ac02ec977c228bac66f5a9b82d583580ccd7829f3c958cf6958ea6b562b9ef45","structure":"57f415bf6674c118fdb3a5c47e2db77c796927ede6924d74ec5799e913a40a2f","Triage":"b2c77132f835b623b172c8f99ad8d366dbc47c2dec438f10f6e023db878cdea2","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"ddce1b0b857306964284c9c285b8a996370dd76b6309230674d6ccd71d17a814","Acceptance":"897e278770f87141a32ef2af598e66903151cb5e5ae5f2c8b5941fdb418cbad1","Notes":"9e7f33c1f2ee261e83f128d2b3c45daa661f8010b50d7218e9c0f22c249b5ab3"}
---
# Decide which suites the checkout must run

## Triage

components: yes | tool/test_target.dart:8 | Store and inventory meet here.
state: yes | tool/test_target.dart:8 | Current child state controls eligibility.
concurrency: no | tool/test_target.dart:8 | Decide over immutable inputs.
boundary: yes | tool/test_target.dart:8 | Paths cross OS conventions.
volume: yes | tool/test_target.dart:8 | Index shared claims once.
harm: yes | tool/test_target.dart:8 | Dropping a passing suite masks regressions.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Implement selection over a validated graph with effective lock facts and one inventory of committed and discovered suites. Return deterministic run and skipped paths with owning IDs and errors. Follow Design#selection, including future retirement through a shared predicate.

## Acceptance

- New verified suites skip only for entirely live claims including active, blocked and renamed live steps. A terminal, unlocked or pre-existing claim runs.
- Reject orphan or changed skip candidates, missing live suites, unsafe aliases, and empty runs. Honor marker deletion and approved bytes without consulting history.
- Index paths once; helpers are never independent targets. Finished claims follow epic notes.

## Notes

Astra baseline: test/ci_suite_selection_test.dart. Local-only bootstrap lock: no individual pushes. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
