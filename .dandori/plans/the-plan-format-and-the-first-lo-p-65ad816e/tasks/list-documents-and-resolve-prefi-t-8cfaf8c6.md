---
format: 1
id: "t-8cfaf8c6b19c41ddb0102cea995b9339"
kind: "task"
status: "done"
summary: "Filter the tree and select a record or a single design block."
parent: "s-615b07599dd64eb0ac2dd8aabcd50318"
depends: ["t-cd4abf5f0b7f471183bce48ab22915de"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#discovery","p-65ad816e95fc4c97b4ab0269df528f39#commands","p-65ad816e95fc4c97b4ab0269df528f39#handoff"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:17Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:19Z","reason":"Implemented in commits 8f32bf0 and 3069d7a and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"8bec3c9b3b6e9580ef8949345f6a3c19fa6cd8a03bf966d2eec6256cb3a230c2","structure":"e8239873fe9799d5620e77bc9c9d9d1f7aed226c3f41436de45d9c1085a84c9f","Work":"674ceeb8d891fc1d0c716e9d22522b9247f6598eee912455e6771bf0ace2c536","Acceptance":"8a1704aa1f5070582c612de76975e832cd123c7db3e0e2a35aa76f095cfe584f","Notes":"a23a4070ac996051f800ab64123b07572acabfb5df23544fa819403d7f2d1f02"}
---
# List documents and resolve prefixes

## Work

Implement list, show, prefix resolution and plain and JSON result rendering. Keep ordering independent of store enumeration.

Resolve kind prefixes and status filters through `Workflow`. Ask `DocumentCodec` for design blocks instead of scanning Markdown in list or show.

## Acceptance

- Filters combine across kind, status, plan and case-insensitive title and summary words. Tree order survives filtering.
- Short, unknown and ambiguous prefixes are refused. Ambiguity lists full matches. A unique prefix works in a block address.
- An item includes criteria, relatives and inherited blocks once each. Block lookup excludes unrelated sections.
- Lookup and filtering use the same kind and status definitions as validation. The CLI renders the blocks the engine selects without parsing headings.

## Notes

Astra owns the locked tests in `test/discovery_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
