---
format: 1
id: "e-bb4fa06b48625f0f3b6fa734fe59ef9c"
kind: "epic"
status: "done"
summary: "Keep proposal acceptance with the selected workflow"
parent: "p-f7ca24966485a4e2ff8e4191f41e290e"
depends: []
design: ["p-f7ca24966485a4e2ff8e4191f41e290e#context","p-f7ca24966485a4e2ff8e4191f41e290e#decisions","p-f7ca24966485a4e2ff8e4191f41e290e#modules","p-f7ca24966485a4e2ff8e4191f41e290e#interactions","p-f7ca24966485a4e2ff8e4191f41e290e#state","p-f7ca24966485a4e2ff8e4191f41e290e#recovery","p-f7ca24966485a4e2ff8e4191f41e290e#changes","p-f7ca24966485a4e2ff8e4191f41e290e#split","p-f7ca24966485a4e2ff8e4191f41e290e#limits","p-f7ca24966485a4e2ff8e4191f41e290e#recheck","p-f7ca24966485a4e2ff8e4191f41e290e#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T04:00:13Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-24T15:21:56Z","reason":"Both stories s-0b5fb6ca and s-661aab8b are done. Replay of a4b61a2e against main 9ae7354 has no differences over 245 records and 1,191 prefixes. CI run 51602959698 attempt 1 passed on Windows, macOS and Linux. The owner approved finishing on 2026-12-24 on item 644."}
seal: {"metadata":"ed61d02bd2bc1f88b538379cec5af075be9439585a45b200c4f3901670f14d0e","structure":"60137688f91cd13ed439503739393502a637e4a627bc10b276b406292af1e1cb","Outcome":"7b2b55db19ff4e1f2ad4cb9cd69d9595e5d62e473244b2317a6c0887a8d39ba1","Acceptance":"f411be64c417cb420cb23943dedc1eb0ffc3fd38f22a294b53c115f8a0d2cf13","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep proposal acceptance with the selected workflow

## Outcome

Only the selected owner defines proposal policy. The shipped workflow retains risk and diagnoses interrupted releases without a core approval shortcut.

## Acceptance

- Finish the threshold story on its reviewed code before starting the policy story. Recount against Design#limits after each.
- Keep default history, output, locks and digests. Check the golden rule and import budget. Leave later review and generation work out.

## Notes

None.
