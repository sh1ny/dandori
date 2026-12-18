---
format: 1
id: "t-d5776d1d0129440f8c1ddc61ae4e16ca"
kind: "task"
status: "done"
summary: "Select ready tasks and explain what remains before parent completion."
parent: "s-a87aa31cb3d04924adfed90a4627f3ca"
depends: ["t-a5664d45ded148609c3b7fc3489fad61"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#states","p-65ad816e95fc4c97b4ab0269df528f39#evidence","p-65ad816e95fc4c97b4ab0269df528f39#handoff","p-65ad816e95fc4c97b4ab0269df528f39#commands"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:20Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:21Z","reason":"Implemented in commits f69c97a and c3ed780 and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"a0961faf97629b327dbf39d667df75dd95621760f3ed82cb102193c0b7ef595e","structure":"349a66fe5d6657528b7ea9527904e3d5513ae4373691b777c97d57bd9e2b9f01","Work":"a4dd045398644b4321f242cbf983f84ec82b56d7be633fe8b6450464e56be16b","Acceptance":"d10e2c49b50a1ac1aa7d97c66404c55b5ee2cd955315bf0432989a368a6daac7","Notes":"53b5315fb67f6aee2c991fcd1cfab179cf0d2b7054784deadd5a5eeb284cc28d"}
---
# Run and finish work in dependency order

## Work

Implement next, start, block, resume, finish and drop. Use tree order and check each transition against a fresh snapshot.

Use workflow state categories to select ready work. Dispatch action names through `TransitionSpec` and run the checks it names against the current snapshot. Use the same child completion check for finish and for the guidance in next.

## Acceptance

- Next returns an eligible task with the same context as show. Assignment filters, blocked ancestors and dependencies affect selection. Selection never claims work.
- Refuse unauthorized actions, missing reasons and unsafe drops. Resume restores the pre-block state even after a Notes edit.
- No-ready results name each eligible parent, its person, command and prerequisites. Closing children never finishes a parent. Require evidence at each level.
- The `parentChildrenComplete` check controls parent completion. Next explains the same unmet prerequisites that prevent finish. Resume follows the transition rule for restoring the state before a block.

## Notes

Astra owns the locked tests in `test/execution_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
