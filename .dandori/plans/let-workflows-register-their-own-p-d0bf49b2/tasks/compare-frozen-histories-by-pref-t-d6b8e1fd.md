---
format: 2
id: "t-d6b8e1fd2a4f2f0bdafb39947c472f48"
kind: "task"
status: "active"
summary: "Compare frozen histories by prefix"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-22f61cdbda41c16de0ace2e7db65ece8"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:30Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:54:07Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:41:22Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T06:18:36Z"}
complexity: "complex"
seal: {"metadata":"e61f83a50394138116e93768846984443bdf62b941416a25f3835f76f77d1bd3","structure":"2416956a80b8d935107f884250632b7c82c01b7195b972222d6f9fe05a8e09bf","Triage":"7aa4e590f9f3ec34e0040706571eca3ba846dac5621b6642feb3fff6d1b080af","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"9e768749ebf73006877d91e516d7f060edc58e1ba75aa7aaefe5d7d03e781000","Acceptance":"a34060a83009c2f7e429278322ab9a51b09e8cc03d1872a4ae62af3dcbf97362","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
- Ship tool/compare_workflow_replay.dart and a mise task taking baseline SHA, candidate SHA and frozen store path. Operator and independent reviewer use the same command and reviewed mapping outside the suite. Pin the integrated baseline and inventory every tracked record by full ID and blob ID. Keep real records out of tests.
- Use isolated processes from both Git snapshots in private scratch directories, identical bytes and policy sources and one read-only inventory. Never write or repair the checkout or store. Verify inputs unchanged and clean up after child exit.
- Keep revision adapters in the tool. Map review, proposalPolicy and every other replay key explicitly to module and logical field. Reject unknown, duplicate or omitted values on either side. No catch-all serialization.
- Decode and check each whole record with its actual owner chain. Compare replayRecordHistory at every nonempty prefix by truncating only in-memory events. Retain final fields and compare final-state diagnostics without treating prefixes as saved documents. Never reseal.
- Sort by ID and event position. Compare canonical status, positions, author pairs, previous blocked status, active and last-pass locks and review, decisions, advice, open findings, pins, release evidence and all other state. Compare ordered diagnostics by rule, path and field, plus full revisions, seals, history, policy digests and graph outcomes.
- Count records and prefixes independently from inventory. Report differences down to the field. Fail on any difference, unsupported state, decode failure on valid inputs or incomplete run. Repeat on a changed baseline.

## Notes

None.
