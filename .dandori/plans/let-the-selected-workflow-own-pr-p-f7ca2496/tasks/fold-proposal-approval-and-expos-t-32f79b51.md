---
format: 2
id: "t-32f79b51a50be83df97dec1a83892316"
kind: "task"
status: "active"
summary: "Fold proposal approval and expose pinned sources for repair"
parent: "s-661aab8b734996b3dc62544ac3c6f889"
depends: ["t-9f50a5111d30c9ac4cd6108253611a25"]
design: ["p-f7ca24966485a4e2ff8e4191f41e290e#context","p-f7ca24966485a4e2ff8e4191f41e290e#decisions","p-f7ca24966485a4e2ff8e4191f41e290e#modules","p-f7ca24966485a4e2ff8e4191f41e290e#interactions","p-f7ca24966485a4e2ff8e4191f41e290e#state","p-f7ca24966485a4e2ff8e4191f41e290e#recovery","p-f7ca24966485a4e2ff8e4191f41e290e#changes","p-f7ca24966485a4e2ff8e4191f41e290e#split","p-f7ca24966485a4e2ff8e4191f41e290e#limits","p-f7ca24966485a4e2ff8e4191f41e290e#recheck","p-f7ca24966485a4e2ff8e4191f41e290e#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T04:00:42Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T05:43:02Z"}
complexity: "complex"
seal: {"metadata":"5b1ec635fe50553c2f42e3fcedfc8c186c70e31c3bb5a61e0189ec8e16cdc974","structure":"e507897c452654bc5e4706e4c51401fefcc6a2d25b109187f5d1fafa638ccf86","Triage":"3ce4b92f7f29851fb87e44ef61744f2b301c45608cc72f084d39483d12993c54","Design detail":"b47208fff0a938b13ed0ce0316b6641c3bcc9341e4b65c9bb554103ffee0526c","Work":"d68a1f93905820882bfcf659280314448b8d5df9462c465a64eed139e68d9420","Acceptance":"abb2e39c3a3221cf52e8031faf019c9ceae57f1629abf34f0889e23133c95d9c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Fold proposal approval and expose pinned sources for repair

## Triage

components: yes | lib/src/code_review.dart:3440 | The live gate and replay must agree.
state: yes | lib/src/triage.dart:466 | Retain risk across submissions.
concurrency: yes | lib/src/guarded_commit.dart:630 | Publication may stop after the root.
boundary: yes | lib/src/release.dart:431 | Recovery needs ordered identities only.
volume: yes | lib/src/discovery.dart:1125 | Display must not repeat gate work.
harm: yes | lib/src/integrity.dart:803 | A child grant is not approval.

## Design detail

context: Start only after the threshold story is reviewed and finished.
decisions: Move the state, gate and prompt together. Delete the grant shortcut.
interactions: Use the existing checks and internal source getter in Design#recovery.
state: Retain the first pin, highest rank and separate owner and code decisions.
limits: No new public hooks, generation rules or extra Git calls.
verification: Run seam_proposal_policy and the existing guard, planning, approval and comparison fixtures.

## Work

Implement Design#state, #interactions and #recovery. Update both probe imports as needed and remove the flag row on both sides. Document the changed answers.

## Acceptance

- Preserve pins, floors, packets, prompts and refusals across restart. Any child grant without approval still needs the hold at the minimum on any gated step. Exercise code acceptance through finish.
- Keep sealed bytes, pending reads, repair order and primary errors. Only the six failures can append drift. Use the affected fold, not history scans or core policy keys.
- Match guidance and actions, counts and JSON against captures. Keep private policy out of core and public callbacks. Compare all remaining state including both acceptance flags.

## Notes

None.
