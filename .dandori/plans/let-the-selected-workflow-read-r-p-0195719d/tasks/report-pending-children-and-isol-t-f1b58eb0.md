---
format: 2
id: "t-f1b58eb0f22bcb172c63db7fb82919d7"
kind: "task"
status: "done"
summary: "Report pending children and isolate only missing-child errors"
parent: "s-1fcdc76646e16263716efa8eb5a3dceb"
depends: ["t-af6c6c0041db15d0ab2c1a4724088eb1"]
design: ["p-0195719d0746614dfc56c06e40bff7c4#context","p-0195719d0746614dfc56c06e40bff7c4#decisions","p-0195719d0746614dfc56c06e40bff7c4#modules","p-0195719d0746614dfc56c06e40bff7c4#interactions","p-0195719d0746614dfc56c06e40bff7c4#state","p-0195719d0746614dfc56c06e40bff7c4#limits","p-0195719d0746614dfc56c06e40bff7c4#verification","p-0195719d0746614dfc56c06e40bff7c4#changes","p-0195719d0746614dfc56c06e40bff7c4#locks","p-0195719d0746614dfc56c06e40bff7c4#output"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T19:44:03Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T21:06:04Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T21:36:12Z","reason":"Commits 24aa85d and 05fd05c give pending output, the show slot and prime to the selected producer. seam_receipt_output_test passes 17 of 17 here. CI passes on Ubuntu, Windows and macOS at 24aa85d (run 51848572339). At 05fd05c, which adds tests only, it passes on Ubuntu and Windows (run 51849692761), and macOS got no runner."}
complexity: "complex"
seal: {"metadata":"aa0b675b01e65d86d3d25966a4c7ab6e9006a0eecffc713a8d5551f10b84396d","structure":"93eaf7a260840df345238c530f467c9ce09a8e2d66e9d5fbc2ce381c1cb81f04","Triage":"804f0d4b1aa2f17bc438602d63dc6563d022451f0e3d22ecff642e73507672a0","Design detail":"871a8d4d6f37b09d43ca0fd352e8215961a958991440a04f827f45fbfbbb628c","Work":"a7d60847b21dac9b53d53d547bb0a1a24b77ca25b4b830e005bb2c4b0bf96efe","Acceptance":"0e3a76871a712ea58946636b3099b5661463f5be4b7edec4cb16950714b704f0","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Report pending children and isolate only missing-child errors

## Triage

components: yes | lib/src/engine.dart:978 | Three commands share pending rows.
state: yes | lib/src/prime.dart:130 | An unrelated error must block a briefing.
concurrency: no | lib/src/graph.dart:863 | Read only the current snapshot.
boundary: yes | lib/src/core/checks.dart:1512 | Module claims can collide with show.
volume: no | lib/src/engine.dart:868 | Reuse the ordered projection.
harm: yes | lib/src/prime.dart:165 | Overbroad isolation hides faults.

## Design detail

context: p-0195719d0746614dfc56c06e40bff7c4#context
decisions: p-0195719d0746614dfc56c06e40bff7c4#decisions
interactions: p-0195719d0746614dfc56c06e40bff7c4#interactions
state: p-0195719d0746614dfc56c06e40bff7c4#state
limits: p-0195719d0746614dfc56c06e40bff7c4#limits
verification: p-0195719d0746614dfc56c06e40bff7c4#verification

## Work

Use the bound index from the preceding task. Implement Design#output and #changes 2-3. Use pendingLabel on check, list and show. The owner chose `Release pending: missing generated children: IDs` for plain show, with Release from pendingLabel. Leave planning_recovery_test.dart unchanged. Update unlocked seam_review_fixes_test.dart:4694,4706,4798,4835-4836 per Design#locks. Do not remove the engine import yet.

## Acceptance

- Preserve ordered check, list and show payloads, omissions, error-only rows, filtered list, exits and warnings. Keep plain check and list. No new pending rows on next or prime.
- Allow releasePending on next and on show without production. Refuse occupied show slots even if production arrives by patch or version override. Preserve anchors, namespaces and other load behavior.
- Only the real missing-child error at a present item stays local to prime. An unrelated error with the same code remains global.

## Notes

None.
