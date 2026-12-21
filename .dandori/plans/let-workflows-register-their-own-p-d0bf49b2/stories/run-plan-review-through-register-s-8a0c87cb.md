---
format: 3
id: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
kind: "story"
status: "open"
summary: "Run plan review through registered rules"
parent: "e-f6d0b9d8f6e0d905c55ffd43876d1a0f"
depends: []
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:15Z"}
seal: {"metadata":"3ef4185a9a83200ebd03ad421b8e5ea072aeffafae3bd9479313fb6083600b00","structure":"55280ecd36e5d06408d09a51d002ba5511de7704b4583f86f192902e80051ba3","Scenario":"3c0113a1b1c07569bb3a60d45a587450f2400afad8b36d4c04d220cf508bacd9","Acceptance":"5ea035d4f638a2aebbe40d67771ab5f938183233fe590722d4111afced7ff434","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Run plan review through registered rules

## Scenario

An owner must get the same verdict, evidence and locks after the rules leave the engine.

## Acceptance

- Live writes and offline replay agree at every prefix. Questions, pinned cycles and independent decisions survive the move.
- A malformed desk code fails create, edit, import and decode. Valid bodies round trip with their original bytes and revision.
- Blocking questions prevent a pass and invalidate locked history under their distinct rules. Nonblocking rows and None. still work.
- A standalone custom cycle needs no reviewer. Missing bindings fail. The first submission pins one limit and replay preserves unpinned legacy budgets.
- Renamed evidence and legacy reports still work. Self-review, bad citations and unresolved blockers refuse without writes. Change and plan histories retain their locks.
- Both inventories and all prefixes match. Missing state or rows cause nonzero exit with ID and position. Report SHAs, digest and counts without modifying the checkout.

## Notes

None.
