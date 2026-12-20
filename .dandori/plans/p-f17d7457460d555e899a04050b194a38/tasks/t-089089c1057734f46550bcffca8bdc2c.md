---
format: 2
id: "t-089089c1057734f46550bcffca8bdc2c"
kind: "task"
status: "done"
summary: "Prove dropped-suite retirement across all gates"
parent: "s-a246dfc433707dbc61621d6755006ca9"
depends: ["t-f90c1f6fc9d78070a2d803c725f9a16c"]
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#selection"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:33:52Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:52:25Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:58:30Z","reason":"Landed in 6ddd46f; 3-OS CI run 50561947212 (https://github.com/sh1ny/dandori/actions/runs/50561947212) green and test/git_retirement_test.dart passed locally."}
complexity: "complex"
seal: {"metadata":"bdce199f3950f41696c764db1e19ca0f4d56dbc27c7e1410d1601599019f930a","structure":"2da397a3e92fa7ff2faea278eac535bafda185a96e3575c392b1f097db0e9a24","Triage":"855f6d130bf2ab187f92d31119c429a81b28b3ad892246956220e63295ab24f2","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"df1fe20dd7b7e77cb71708307fdd1dec9a4dafbf64941237c2f8e4e6b92a8d79","Acceptance":"c2726eeb0235ba76e2555ba683bed2ed50773f362db6626ba7ed102feccd4b1f","Notes":"6632e7f73a3beda1e85473b521b5138decb9839b3da99ddd0c956c41dc804c5a"}
---
# Prove dropped-suite retirement across all gates

## Triage

components: yes | lib/src/test_lock.dart:1074 | One decision across verification and selection.
state: yes | lib/src/test_lock.dart:1074 | Proofs retain retired path and task.
concurrency: yes | lib/src/test_lock.dart:1074 | Check reviewed and tested trees separately.
boundary: yes | lib/src/test_lock.dart:1074 | Owner drop authorizes only exact absence.
volume: yes | lib/src/test_lock.dart:1074 | Index cross-unit claims.
harm: yes | lib/src/test_lock.dart:1074 | Deletion must not remove live coverage.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Share one retirement predicate between selection and review. Require every claim introduced and bound to a workflow dropped outcome, and absence from the actual tested tree and checkout for CI. Keep original manifest and grants.

## Acceptance

- A present dropped suite runs. Only authorized committed deletion becomes a visible retirement with path and task in CI, proofs and reviewer packets.
- Submission, pass, direct and merge finish and offline graph replay reject missing, conflicting or forged retirement evidence. Never retire helpers, pre-existing files or shared surviving claims.

## Notes

Astra baseline: test/git_retirement_test.dart. Activate reviewed planner input only after green bootstrap CI, in this story’s lock commit. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
