---
format: 2
id: "t-d6b8e1fd2a4f2f0bdafb39947c472f48"
kind: "task"
status: "open"
summary: "Compare frozen histories by prefix"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-22f61cdbda41c16de0ace2e7db65ece8"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:30Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:54:07Z","section":"Acceptance"}
complexity: "complex"
seal: {"metadata":"b142f0ceb803ad4a2387c020d45f40de90cd7a61b20de50f10974f05579aab7d","structure":"2416956a80b8d935107f884250632b7c82c01b7195b972222d6f9fe05a8e09bf","Triage":"7aa4e590f9f3ec34e0040706571eca3ba846dac5621b6642feb3fff6d1b080af","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"9e768749ebf73006877d91e516d7f060edc58e1ba75aa7aaefe5d7d03e781000","Acceptance":"8accd085cbece1e8cdbb6099a596ec21361bb407845bf79147da7a4786b79dc9","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Compare frozen histories by prefix

## Triage

components: yes | lib/src/integrity.dart:168 | Ship the read-only comparison tool and mise task with two SHA inputs and one frozen store. Review canonical adapters for all state keys and map old review, cycle and proposal state explicitly.
state: yes | lib/src/integrity.dart:168 | Preserve event positions and resulting locks.
concurrency: yes | lib/src/integrity.dart:168 | Interleaved callers must not share mutable configuration.
boundary: yes | lib/src/integrity.dart:168 | Both inventories and all prefixes match. Missing state or rows cause nonzero exit with ID and position. Report SHAs, digest and counts without modifying the checkout.
volume: yes | lib/src/integrity.dart:168 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/integrity.dart:168 | Inconsistent replay could authorize an invalid pass.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Ship the read-only comparison tool and mise task with two SHA inputs and one frozen store. Review canonical adapters for all state keys and map old review, cycle and proposal state explicitly.

## Acceptance

- Both inventories and all prefixes match. Missing state or rows cause nonzero exit with ID and position. Report SHAs, digest and counts without modifying the checkout.
- Complete t-7a910d582707fc4346cbd0b34d8a2710 before comparing prefixes so the comparison exercises the shipped verdict fold.

## Notes

None.
