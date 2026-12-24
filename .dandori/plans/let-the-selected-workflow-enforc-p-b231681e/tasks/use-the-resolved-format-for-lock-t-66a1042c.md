---
format: 2
id: "t-66a1042c345d993fa690782b12ca11c2"
kind: "task"
status: "done"
summary: "Use the resolved format for lock and comparison proofs"
parent: "s-59d31c8129db8301d7444070b1f85c41"
depends: ["t-43f2b421d4c78fe4e8d000782096db31"]
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#comparison","p-b231681eeca32feb60a5f7092b291df2#changes","p-b231681eeca32feb60a5f7092b291df2#patches"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:19:08Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T00:08:45Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T00:42:24Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T00:49:36Z","reason":"Built in 6a7fa39. seam_lock_proof passes 17 of 17 and seam_lock_format 55 of 55. Replay against d797516 has zero differences over 1123 prefixes. CI run 51475748066 passed on Ubuntu and Windows; macOS was waiting for a runner. https://github.com/sh1ny/dandori/actions/runs/51475748066"}
complexity: "complex"
seal: {"metadata":"c8cdda52157dcc66cd6681730758e002a30bf71b9174fc9fd1f3ae4339f106a9","structure":"0d2cdaaa9376921a3b52bfdc378fd804d1d13e6e188033788b99bb5c91157fc7","Triage":"b802f8497e0014a3d2923152a668cb351fe81fb7842e009b9ccac3d7ddcc7005","Design detail":"5e2b4d3bae2943d021b849ae531fea61f331407c812465063e658477bbb1b50c","Work":"640798a12a5878638b6a867c107d2bd91d251d00e93f93d7c7983a6c46f51fe9","Acceptance":"58fcbc79a2a0f541c156f90f73031f777f3da407a3fa35d056dd36f4bbe1d178","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Use the resolved format for lock and comparison proofs

## Triage

components: yes | lib/src/code_review.dart:650 | Review and locks share effective settings.
state: yes | lib/src/test_lock.dart:1537 | Historical proofs cannot be reinterpreted.
concurrency: yes | lib/src/test_lock.dart:918 | HEAD can move between reads.
boundary: yes | lib/src/test_lock.dart:1841 | An approval binds one replacement.
volume: yes | lib/src/test_lock.dart:1398 | Check sizes before reading blobs.
harm: yes | lib/src/code_review.dart:3175 | A wrong tested tree cannot close work.

## Design detail

context: The shipped checks need the resolved version, not createFormat.
decisions: Use the same reader for snapshots, preparation and replay.
interactions: Keep comparison and approvals outside the store lock.
state: Read pinned policy where required and preserve current grant inputs.
limits: No extra Git reads or new event fields.
verification: Run seam_lock_proof, planning and git_lock fixtures and affected review and CI suites.

## Work

Switch every consumer to the first task’s reader. Remove TestLockSpec and KindSpec.testLock including copies. Leave the graph and waiting calls in place until story two. Keep comparison_scope and code_review in place.
Pass the “exported types and nested callback inputs cannot expose lock policy” test in test/seam_lock_proof_test.dart before finishing this task.

## Acceptance

- All Design#state cases keep their allowed and refused live and replay outcomes, including old and empty manifests, repeated grants, invalid upgrades, pending bytes, missing files, finished and dropped claims. Check unchanged records on refusal.
- Preserve head checks, Git order, bounds, ancestry, approval rechecks, evidence field resolution, packet, proof and digest captures in Design#comparison, including tested trees. Offline checks never read Git. Keep CI selection and test targeting unchanged.
- A story patch can exclude verified paths from the 100 and 400 changed-line raises and reduce reviewers, never weaken enforcement or change stored policy. Document this consequence and the change default in the workflow reference. Older formats and interleaved settings remain independent.

## Notes

None.
