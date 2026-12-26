---
format: 2
id: "t-284fceca2d23bd952e99a57460bc043e"
kind: "task"
status: "done"
summary: "Recover missing children and remove core policy imports"
parent: "s-1ece002e375a2d8a31cf59b441582aae"
depends: ["t-f1b58eb0f22bcb172c63db7fb82919d7"]
design: ["p-0195719d0746614dfc56c06e40bff7c4#context","p-0195719d0746614dfc56c06e40bff7c4#decisions","p-0195719d0746614dfc56c06e40bff7c4#modules","p-0195719d0746614dfc56c06e40bff7c4#interactions","p-0195719d0746614dfc56c06e40bff7c4#state","p-0195719d0746614dfc56c06e40bff7c4#limits","p-0195719d0746614dfc56c06e40bff7c4#verification","p-0195719d0746614dfc56c06e40bff7c4#changes","p-0195719d0746614dfc56c06e40bff7c4#locks","p-0195719d0746614dfc56c06e40bff7c4#guard","p-0195719d0746614dfc56c06e40bff7c4#boundary"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T19:44:06Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-26T07:09:33Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-26T08:51:47Z","reason":"The locked suites pass here (21, 17 and 5), and CI run 51923255657 is green on Ubuntu, Windows and macOS."}
complexity: "complex"
seal: {"metadata":"3df09fabf55503c8bd1cd8cc930963169a80a2ab5ae8d9b82bb4553946509f17","structure":"671751d5f81ee9ee86616bfdf072ee28c2d7eef0e84680a49ddb5296895e9814","Triage":"c792a3512fd55d8939ca95c3efb3f073f2d65af8abb92492f3a2a4fc8f5042df","Design detail":"871a8d4d6f37b09d43ca0fd352e8215961a958991440a04f827f45fbfbbb628c","Work":"f7603f46774f5f9bf931f5e6db76a4187169a055f07408909c2fba76864cebd9","Acceptance":"f4f804198250378a685bc4949b0da249b58f9d3de941e67b75b8d1c7f0aac209","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Recover missing children and remove core policy imports

## Triage

components: yes | lib/src/discovery.dart:1196 | Advice must match create.
state: yes | lib/src/release.dart:624 | Reconstruct the recorded order.
concurrency: yes | lib/src/guarded_commit.dart:1887 | A competing writer can finish first.
boundary: yes | lib/src/engine.dart:1741 | Refuse manual creation by binding alone.
volume: yes | lib/src/guarded_commit.dart:666 | Reuse the view index.
harm: yes | lib/src/guarded_commit.dart:703 | A present sibling may have advanced.

## Design detail

context: p-0195719d0746614dfc56c06e40bff7c4#context
decisions: p-0195719d0746614dfc56c06e40bff7c4#decisions
interactions: p-0195719d0746614dfc56c06e40bff7c4#interactions
state: p-0195719d0746614dfc56c06e40bff7c4#state
limits: p-0195719d0746614dfc56c06e40bff7c4#limits
verification: p-0195719d0746614dfc56c06e40bff7c4#verification

## Work

Start code only after the preceding story is reviewed and finished. Move the read, assembly and reconstruction as in Design#decisions, #state and #guard. Remove discovery.dart:1196-1201 with its import. Update docs/workflow-reference.md for all Design#changes. Repeat the generated comparison with main outside tests before the first code review using Mastermind/projects/dandori/tools/generated-workflow-compare.

Apply entry 5 for manual refusal and all guard diagnostics. The owner chose `let a live command create the missing children`, `Run an ordinary guarded command to create the missing children, then retry "dandori migrate-store".` and `(children generated at T by A)` instead of the three batch phrases. Keep actor, time, IDs, advice, codes, fields and order.

Approved under test/ exactly as in Design#locks: change import and function name only at support/seam_proposal_recovery.dart:5,84,231 and seam_release_production_test.dart:5,160. Leave recovery:252 alone. Change seam_review_imports_test.dart:39-43,45,100,103-107,109,118,139-140,142-143. At planning_release_test.dart:62-65 use refused with graph.generated_children_only. No planning_recovery edit. Update unlocked release_policy_hosts_test.dart:18-19,363,583,647 for moves. At :595 replace only `but rated work has $count bullets.` with `but the workflow generated $count drafts.` Keep both counts and the code checks.

## Acceptance

- Manual advice agrees with creation for ordinary evidence. Bound parents still refuse manual children. The exact import guard leaves only codec to triage, with no default rules in core or public hooks.
- Preserve repair eligibility, drift order, migration blockers, lock and publication order, paths and bytes across interruptions. Restore only absent children, never overwrite a present sibling or repair on read or preview.

## Notes

None.
