---
format: 1
id: "t-f4c156e21b1dc3be01be6f8e5b330841"
kind: "task"
status: "done"
summary: "Bind transition approvals and protect terminal receipts"
parent: "s-87d4308bdbcab2748d1555673ae72061"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#approval","p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:09Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:27Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:41:14Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:15:15Z","reason":"Implemented approval_channels and enabled test/approval_channels_test.dart; CI run https://github.com/sh1ny/dandori/actions/runs/50497318609 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"2990ccf8e2fec670c8953bd0c6c88cf202dd8cf159cb4d6e30d6ae64e8dbfaa9","structure":"cf091d257696d85df505a7eb7b90e58dc898d8472e48bd4ed76cc61a690eb6c2","Work":"de0b10fc1f4b2b98a4340faa856f2420b45ec40d8cd4becdd6e1b2e2b2cbe123","Acceptance":"d9bfe70a4521a90c63d6f01d3659ec99b09220862ff1c052135dd00ef5b513b3","Notes":"afd85f91c486f50b808dcde3b8077ecda05e9201f629cc84c1f5124482499922"}
---
# Bind transition approvals and protect terminal receipts

## Work

Add closed ID-addressed bindings, protected receipt and honest terminal channel. Preserve historical channels, old guards, advice, typed confirmation, pass binding and full relock checks.

## Acceptance

- Only the chosen allowed provider can authorize. Reject non-owner, agent, pipe, stale subject or changed snapshot. Preview never asks. Replay checks binding and source without lookup.
- An ordinary action cannot forge the receipt. No default evidence names in the engine.
- As part of this task remove only the pending tag from `test/approval_channels_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/approval_channels_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
