---
format: 2
id: "t-af6c6c0041db15d0ab2c1a4724088eb1"
kind: "task"
status: "done"
summary: "Bind receipt reads, claims and code approval"
parent: "s-1fcdc76646e16263716efa8eb5a3dceb"
depends: []
design: ["p-0195719d0746614dfc56c06e40bff7c4#context","p-0195719d0746614dfc56c06e40bff7c4#decisions","p-0195719d0746614dfc56c06e40bff7c4#modules","p-0195719d0746614dfc56c06e40bff7c4#interactions","p-0195719d0746614dfc56c06e40bff7c4#state","p-0195719d0746614dfc56c06e40bff7c4#limits","p-0195719d0746614dfc56c06e40bff7c4#verification","p-0195719d0746614dfc56c06e40bff7c4#changes","p-0195719d0746614dfc56c06e40bff7c4#locks","p-0195719d0746614dfc56c06e40bff7c4#guard"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T19:44:00Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T20:51:53Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T21:05:52Z","reason":"Commit e71f986 reads receipts through the selected producer. seam_receipt_reads_test passes 21 of 21 here. CI run 51847019251 passes on Ubuntu and Windows, and its macOS job is still waiting for a runner."}
complexity: "complex"
seal: {"metadata":"887aab495dd1379ed42d89356ec2d5f63fb926720611b50292adaa972d1d0227","structure":"a824d4a2669ed9b58fde9858fe0f8b23a11ff5a0437ad4146742046325d1485a","Triage":"2f0349abdd30e9cc720963c1a23440868440fdd4a9a991b943d708a4af9771b6","Design detail":"871a8d4d6f37b09d43ca0fd352e8215961a958991440a04f827f45fbfbbb628c","Work":"94eaf1ed66ede6070632ccd119f5ee6b4a7558a3e2c2854970a682585b858432","Acceptance":"fe329fa8d3009fe8e36a9c6c687e6ddedae236d75d882f592ecce3fc7f4208d1","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind receipt reads, claims and code approval

## Triage

components: yes | lib/src/code_review.dart:3583 | Approval and graph checks share the read.
state: yes | lib/src/release.dart:377 | The first map controls ownership.
concurrency: yes | lib/src/guarded_commit.dart:1579 | A fresh view needs fresh claims.
boundary: yes | lib/src/core/checks.dart:549 | The selected producer supplies the reader.
volume: yes | lib/src/graph.dart:690 | Index once per view.
harm: yes | lib/src/integrity.dart:788 | A false absence can authorize another write.

## Design detail

context: p-0195719d0746614dfc56c06e40bff7c4#context
decisions: p-0195719d0746614dfc56c06e40bff7c4#decisions
interactions: p-0195719d0746614dfc56c06e40bff7c4#interactions
state: p-0195719d0746614dfc56c06e40bff7c4#state
limits: p-0195719d0746614dfc56c06e40bff7c4#limits
verification: p-0195719d0746614dfc56c06e40bff7c4#verification

## Work

Implement Design#modules, #interactions and #state through indexing. Keep the shared read in release.dart until cutover. Add sourceField and receipts together. Move indexChildClaims to graph.dart using :690-696, not graph.kindOf. Keep reconstruction on the same view. Adapt existing consumers now, including replay, completion and guard exclusions. Leave the discovery read and all seven imports live.

Approved test/support/seam_release_binding.dart: import releaseReceipts from release.dart before :1 and insert `sourceField: 'Scenes',` and `receipts: releaseReceipts,` after :39. Forward both in unlocked release_policy_hosts_test.dart:129-146. No other older test edits here.

## Acceptance

- Unbound evidence has no batch effects on graph, completion, claims, writes, import, migration or approval. Bound formats preserve first map, loose order, pre-walk checks, prefix ownership, missing reservations and error order. Preserve sealed events and digests.
- Both approval paths distinguish absent, empty and ordered IDs. Reject wrong order on replay. A retained input cannot change the store.
- Propagate a thrown read as an exception or distinct failure, never null. Graph validation reports record.format once. No writes, second receipt or freed ID, including import which skips the initial graph check.

## Notes

None.
