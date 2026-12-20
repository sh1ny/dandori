---
format: 2
id: "t-403e1d039b56c48e4d9c47ef61a9ef97"
kind: "task"
status: "done"
summary: "Activate validated suite selection and bounded execution"
parent: "s-2cd6930a22a65680d55a0a47491a632b"
depends: ["t-8d6c6615c660ca5a544d5e7ffc7b12ec","t-f90c1f6fc9d78070a2d803c725f9a16c","t-6068b55d13173a3b7c230ce3ed82b909"]
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#selection"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:33:01Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:22:11Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:22:13Z","reason":"Landed in d3edfd0..e692051; 3-OS CI run 50558525010 (https://github.com/sh1ny/dandori/actions/runs/50558525010) passed on ubuntu-latest, macos-latest, and windows-latest, and all 5 bootstrap suites passed locally."}
complexity: "complex"
seal: {"metadata":"3101e0e55f9e60693a628c66f46dc608b1e1aca77cb4b83fd8151caa14a236ef","structure":"bbcc31d8ba0f6f4b30bb8c6f3b5ba439c568a56af43b82a71f48df01bd760e5b","Triage":"ac59ec1fa174f2149cad1e184beeba5fcb0540429e984e5b2225bc4fffd5fb48","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"7b7e8185bef7a337683f344fa754eaad8074c21502a888ad69ccb1d65f6ceb44","Acceptance":"33696cd0060623df606e479a15525c6b63628e91a2a6e873caceb23b5d97ad56","Notes":"4242a66eacd319665b0cb274f0aa180474eaf88bbd2b3e82560f2e164c58b0b3"}
---
# Activate validated suite selection and bounded execution

## Triage

components: yes | tool/test_target.dart:58 | Store loading, Git and process launch converge.
state: yes | tool/test_target.dart:58 | Selection uses a checked snapshot.
concurrency: yes | tool/test_target.dart:58 | Checkout can move before launch.
boundary: yes | tool/test_target.dart:58 | Child argv and job output are external.
volume: yes | tool/test_target.dart:58 | Batch under Windows argv limits.
harm: yes | tool/test_target.dart:58 | A false green masks failures.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Connect tool/test_target.dart to the verified graph, checkout guard, selection and child launcher only after author upgrade. Require CI=true and no arguments. Use a single root and one locked snapshot; release before Git and tests. Preserve local targets. Print path-safe summary and counts to the job and log.

## Acceptance

- Reject absent, empty, corrupt or inconsistent stores, missing or moved identity, unavailable evidence and unsafe inventory before launch. Never fall back to bare dart test.
- Run the exact complement once across bounded argv batches. Propagate child failures including an early batch. Local file, name and tag targets do not select.
- Confirm the upgrade event exists locally before enabling CI; push the full green bootstrap history together and confirm all three jobs before later locks.

## Notes

Astra baseline: test/ci_suite_runner_test.dart. Local-only bootstrap lock: no individual pushes. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
