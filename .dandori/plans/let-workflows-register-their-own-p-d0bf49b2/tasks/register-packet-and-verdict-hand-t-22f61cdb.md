---
format: 2
id: "t-22f61cdbda41c16de0ace2e7db65ece8"
kind: "task"
status: "open"
summary: "Register packet and verdict handling"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-bdaa41290960eda507f932bf3bc12993","t-7bb777bc4ab4bc2d66c8299da114603f"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:27Z"}
complexity: "complex"
seal: {"metadata":"a513c4d296a55877d4f42079aecae7b27ab4377b19b480fe59d6d722d16f5e57","structure":"d42f682e6c370acbfb503776350e266d4b267db1a6f1c961ff077545890414a0","Triage":"a44efc0389d4b3f38388d2ddfbd598035568c6fd985889f00492efea5efa68fb","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"a600eda11f8f775c333288728cf958cccefc2b4d66f706ce68b2cd2253352eea","Acceptance":"ed73214a74e60939f915e0180783e26e4261e328a19e112b6110c863ff37eacc","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Register packet and verdict handling

## Triage

components: yes | lib/src/review.dart:808 | Move plan packet reads, distinct-author checks, verdict roles, advice and live and replay folds to the shipped module. Separate shared proposal state from the host.
state: yes | lib/src/review.dart:808 | Preserve event positions and resulting locks.
concurrency: no | lib/src/review.dart:808 | Read one immutable view without starting another writer.
boundary: yes | lib/src/review.dart:808 | Renamed evidence and legacy reports still work. Self-review, bad citations and unresolved blockers refuse without writes. Change and plan histories retain their locks.
volume: no | lib/src/review.dart:808 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/review.dart:808 | Inconsistent replay could authorize an invalid pass.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Move plan packet reads, distinct-author checks, verdict roles, advice and live and replay folds to the shipped module. Separate shared proposal state from the host.

## Acceptance

- Renamed evidence and legacy reports still work. Self-review, bad citations and unresolved blockers refuse without writes. Change and plan histories retain their locks.

## Notes

None.
