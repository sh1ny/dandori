---
format: 2
id: "t-1bc3506a89e1d92a4a5049127d9e8286"
kind: "task"
status: "open"
summary: "Dispatch section validators by registered ID"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:18Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:36Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:24Z","section":"Acceptance"}
complexity: "involved"
seal: {"metadata":"6a17f7f9baf787cda653b05ec8a12ece06c15b373637ed4ad02ca1d7d3ddd5bd","structure":"360ca923c28bb4df2bf626e99495f9cd98a4bf33e89571ceab367459eecd68d8","Triage":"a5b46cbff96acc6bd6b4a527d0d588357a70c58b11f03fa398ba910d05d91f7f","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"3a93510641bce95c5005e5c02ec958fa1803376a4415535bfa7b732f84531405","Acceptance":"e30a7529f7bc21757f52fb5627eabc8ea08b199342a6f05792513b37d5e57383","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Dispatch section validators by registered ID

## Triage

components: yes | lib/src/codec.dart:1235 | Use a registered parser for custom shapes on every record path. Keep framing and hashing in the codec. Resolve legacy enum inputs to the same IDs.
state: yes | lib/src/codec.dart:1235 | Preserve event positions and resulting locks.
concurrency: no | lib/src/codec.dart:1235 | Read one immutable view without starting another writer.
boundary: yes | lib/src/codec.dart:1235 | A malformed desk code fails create, edit, import and decode. Valid bodies round trip with their original bytes and revision.
volume: no | lib/src/codec.dart:1235 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/codec.dart:1235 | Inconsistent replay could authorize an invalid pass.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Use a registered parser for custom shapes on every record path. Keep framing and hashing in the codec. Resolve legacy enum inputs to the same IDs.

## Acceptance

- A malformed desk code fails create, edit, import and decode. Valid bodies round trip with their original bytes and revision.
- Return a Diagnostic for an invalid body, not a thrown rule string. Carry the rule, location, field, reason and repair through to the caller (item 607).
- Create runs the registered shape validator. If it throws, create fails with a located diagnostic and writes no record. Never fall back to prose.

## Notes

None.
