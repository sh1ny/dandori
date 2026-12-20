---
format: 2
id: "t-6068b55d13173a3b7c230ce3ed82b909"
kind: "task"
status: "done"
summary: "Publish actual checkout identity after setup"
parent: "s-2cd6930a22a65680d55a0a47491a632b"
depends: []
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#selection"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:32:58Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T23:56:06Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:21:48Z","reason":"Landed in d3edfd0..e692051; 3-OS CI run 50558525010 (https://github.com/sh1ny/dandori/actions/runs/50558525010) passed on ubuntu-latest, macos-latest, and windows-latest, and all 5 bootstrap suites passed locally."}
complexity: "complex"
seal: {"metadata":"b3f49dd1f3951f591ef3c999e7bb1805114a94a07841e95184fe3f2930dbe86f","structure":"31d3e1240064d63b2c60792c52d82345d98fcbec20f5c9c75314abe2a69a3a5b","Triage":"93e1cbbf8c8a8e787fb9bbf10edf91965cc2485cda3ca71024cda311c6085bdf","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"e10d983f27581d8dc7bc1592d52e4813a1440c122c0b58612129b1ff1b83d0a8","Acceptance":"dc4e6206462fa7f88d8452c582db2135d09e0e35d09ceb4af663b8fbf2a912ca","Notes":"2764bb2df153fea253b3138b37b8f64724c10d401de1658e9c9ac99ee18ac20b"}
---
# Publish actual checkout identity after setup

## Triage

components: yes | tool/ci_identity.dart:6 | Workflow and summary publisher exchange a SHA.
state: yes | tool/ci_identity.dart:6 | The job retains the checkout output.
concurrency: no | tool/ci_identity.dart:6 | Ordered CI steps hand off one value.
boundary: yes | tool/ci_identity.dart:6 | GitHub environment is external.
volume: no | tool/ci_identity.dart:6 | One small summary per job.
harm: yes | tool/ci_identity.dart:6 | The wrong SHA invalidates evidence.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Replace CI shell rev-parse with gitComparison after dependencies. Use identity step output checkout_sha and DANDORI_CI_CHECKOUT_SHA in the test step. Preserve the explicit SHA publisher entry for existing fixtures and the PR merge versus head summary.

## Acceptance

- Append the validated SHA to GITHUB_OUTPUT without clobbering earlier values. Never substitute event SHA. Missing or invalid job data fails before publishing.
- The CI job obtains a detached shallow checkout SHA through the adapter; preserve run and attempt metadata.

## Notes

Astra baseline: test/ci_checkout_output_test.dart. Local-only bootstrap lock: no individual pushes. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
