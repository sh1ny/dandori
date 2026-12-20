---
format: 2
id: "t-9dfdf778b256fa141ce673285c43f59e"
kind: "task"
status: "done"
summary: "Constrain Git launch and verify commit history"
parent: "s-99c1de18f3c03fd9d0d9b1849ef8ce81"
depends: []
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#reader"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:33:45Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:48:53Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:45:44Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:51:05Z","reason":"Landed in c8777e4; 3-OS CI run 50561344781 (https://github.com/sh1ny/dandori/actions/runs/50561344781) green and test/git_read_contract_test.dart passed locally."}
complexity: "complex"
seal: {"metadata":"c449c55eb738737f035347c7fdc1b2bdd0afe2a5d68e5aca32d9877766c22afb","structure":"05ff318849665cdfdeb659643b5d641bcaff8f0cbf41d6b2225f2dec23805725","Triage":"2a51859ab931daa68f66c6972adb64fd9098e617ec41d483556da1fdd83753ba","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"b688961abaec650321e99382f83b3ca35447a35fdc84da24e1de624505c88d8e","Acceptance":"d832795251687a11a04e0ac90c9965cdfeac9e6f80aa88b82465f501966e56e2","Notes":"10f00e77d8dca207deed2e7ba16123982d821c7d24e7b35587b5583e525ef7aa"}
---
# Constrain Git launch and verify commit history

## Triage

components: yes | lib/src/git_comparison.dart:30 | All Git reads use one launcher.
state: no | lib/src/git_comparison.dart:30 | Never mutate the repository.
concurrency: yes | lib/src/git_comparison.dart:30 | Read HEAD fresh across confirmation.
boundary: yes | lib/src/git_comparison.dart:30 | Execute only trusted binaries.
volume: no | lib/src/git_comparison.dart:30 | One command per queried fact.
harm: yes | lib/src/git_comparison.dart:30 | A repository binary could run as the user.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Adapt Specwright probe, checked execution, HEAD and ancestry to the existing Git source. Enforce physical top level, trusted absolute executable, sanitized direct local-only launch and validated scalar, parent and ancestry answers. Preserve ordered parents, complete-history checks and detached shallow head/tree access. Feed the production launcher into the same internal gitObjectReader tested by the inventory task; keep it out of package:dandori exports. No parallel parser or test-only reader.

## Acceptance

- Dirty and linked checkouts retain index, worktree and refs. Reject nested, bare, wrong-type, missing, abbreviated, malformed and shallow history evidence. Keep non-VCS commands offline.
- Keep source links, upstream revision and complete MIT terms at copy sites and root THIRD_PARTY_NOTICES.md beside LICENSE, not ignored. No pub file list: publish_to is none and native builds create no archives. Include both files when packaging exists, not before.

## Notes

Astra baseline: test/git_read_contract_test.dart. Activate reviewed planner input only after green bootstrap CI, in this story’s lock commit. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
