---
format: 2
id: "t-8d6c6615c660ca5a544d5e7ffc7b12ec"
kind: "task"
status: "done"
summary: "Upgrade the bootstrap lock without guessing ownership"
parent: "s-2cd6930a22a65680d55a0a47491a632b"
depends: ["t-b8201f0fee7998a8618438d847403ad4"]
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#selection"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:32:54Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:48:48Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:22:04Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:22:06Z","reason":"Landed in d3edfd0..e692051; 3-OS CI run 50558525010 (https://github.com/sh1ny/dandori/actions/runs/50558525010) passed on ubuntu-latest, macos-latest, and windows-latest, and all 5 bootstrap suites passed locally."}
complexity: "complex"
seal: {"metadata":"05930e9736ccabe5f01f76e905229de141b7d84ceae24b6ef20a6ad3792503e8","structure":"24cd961c3253b940b3f85deee5f2e32c8c72353e767f438bb275ab2399c7bb7e","Triage":"ddcbbffa335205d45340850039acfabb17440d45760e5984f427fe1f2a431105","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"2563999e6a5ffa7b423db79e963bbdb816038b247a25c579d4b710ac7471261a","Acceptance":"43a6d5a899351985bd15ea99fb86fd758e236bdb3a69318a133262018c75cad9","Notes":"3a20dbcadbd38a4424b5b99c03e4035c8db62a9b6921113b8c663e2855019d98"}
---
# Upgrade the bootstrap lock without guessing ownership

## Triage

components: yes | lib/src/test_lock.dart:817 | Workflow action and replay agree on the mapping.
state: yes | lib/src/test_lock.dart:817 | Upgrade is append-only.
concurrency: yes | lib/src/test_lock.dart:817 | Revalidate after original tree reads.
boundary: yes | lib/src/test_lock.dart:817 | Only the original author binds child IDs.
volume: yes | lib/src/test_lock.dart:817 | Validate one bounded manifest.
harm: yes | lib/src/test_lock.dart:817 | Guessing hides tests.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Add an author-only workflow transition upgrade-lock on an open locked story, preserving status. Input via --text-file: commit, manifestDigest and files (path and task per entry). Verify every original file against the original commit and parents, not today’s HEAD. Append one sealed association event; never replace the original lock. Reuse A’s validation.

## Acceptance

- Require a complete explicit map for a nonempty wholly unassigned lock before submission, with or without prior grants. Never gate approve-test on ownership or upgrade. Grant chains change bytes, not task ownership: after upgrade the latest approved bytes must pass submission, review and finish, and reverting to the original bytes must fail. Derive introduction against the original lock commit and all its parents, not a grant commit. Reject stale digest, wrong commit, wrong actor, partial map, missing evidence and repeat. Dry-run is inert.
- Reopen offline and expose original integrity plus effective assignments and introduction to selection and proof checks. Reject corrupted upgrade replay.
- Astra records the exact bootstrap mapping through this command after implementation, before runner activation.

## Notes

Astra baseline: test/git_lock_upgrade_test.dart. Local-only bootstrap lock: no individual pushes. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
