---
format: 2
id: "t-1bc3506a89e1d92a4a5049127d9e8286"
kind: "task"
status: "done"
summary: "Dispatch section validators by registered ID"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:18Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:36Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:24Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:41:08Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T03:51:33Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T04:06:23Z","reason":"Dispatched section validators by registered string ID across create, replace, import, decode, and encode via SectionSpec.effectiveShapeId and SectionDiagnosticException without falling back to prose. Verified in test/seam_section_test.dart (+2) and test/seam_review_fixes_test.dart (+30). CI green on Windows, Ubuntu, and macOS at 6c6d565d95ad57d771279942ed3211c1b2e94e1b: https://github.com/sh1ny/dandori/actions/runs/50967993392"}
complexity: "involved"
seal: {"metadata":"a64e007d72bd9cc6d11a3ee64d93df70f87643d68088828216c92b3e3d1cb0cb","structure":"360ca923c28bb4df2bf626e99495f9cd98a4bf33e89571ceab367459eecd68d8","Triage":"a5b46cbff96acc6bd6b4a527d0d588357a70c58b11f03fa398ba910d05d91f7f","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"3a93510641bce95c5005e5c02ec958fa1803376a4415535bfa7b732f84531405","Acceptance":"3a05a22e3d1c860727f4f0dddbd8bbe7bc9f6dd23c95d4c55a44a94e39df70c0","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
- A pure validator takes the compiled section, normalized body and relevant item context. Return a parsed value or located diagnostic. Apply one grammar on create, replace, import, decode and encode. Preserve draft recovery restrictions.
- Only core handles Markdown framing, required sections, normalization, hashes and seals. Never rewrite a body in a module. Unknown shapes fail at load. Resolve legacy SectionShape inputs to the same string-ID bindings as YAML. An alias cannot install a missing validator. New shapes require neither an enum case nor a KindSpec getter. Retain the other existing shape implementations.

## Notes

None.
