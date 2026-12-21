---
format: 1
id: "t-e842fba7caf64256b297077c40e1c730"
kind: "task"
status: "done"
summary: "Identify changed sections and reject inconsistent history or review locks."
parent: "s-615b07599dd64eb0ac2dd8aabcd50318"
depends: ["t-d9a31c0f8a3946bd99b8d041c42b91b1"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#markdown","p-65ad816e95fc4c97b4ab0269df528f39#states","p-65ad816e95fc4c97b4ab0269df528f39#evidence","p-65ad816e95fc4c97b4ab0269df528f39#digests","p-65ad816e95fc4c97b4ab0269df528f39#seal"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Notes"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:39:46Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:39:48Z","reason":"Implemented in commits 712e4fa, 3069d7a, and 8626c8a and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"a8cc1fa6591f94f6bb9cb55c5adeff1f572a64c2eb4528c9c936a6e8b678da62","structure":"c603ad83d24f815e06f7932f84d5ae3202efb127f1cdd5170b7b58b0de59ea1a","Work":"58095fcf988d15ecbcf10b151d4b23d8e134ae4b9c675fae883653abbc1f3f6a","Acceptance":"eabcbe62b324b72870b00d4c3ed0a29524a98c3878a903f5b662831f7d599885","Notes":"97e1ae703edf7bcd89565f053e69fd64b19a8bf2971c5d6df9d0d8c3f9457e26"}
---
# Detect edits and validate recorded decisions

## Work

Compute and verify all digests. Report changed draft sections for the import operation without trusting changes to metadata or structure. Replay recorded actions in order.

Use one built-in `const Workflow defaultWorkflow` in `lib/src/workflow.dart`. Its `KindSpec`, `SectionSpec`, `TransitionSpec` and `EditRule` values define the rules for the generic engine. Replay history against the same rules as live writes. Use `DocumentCodec` for document digests. Do not load plugins or user workflow files.

## Acceptance

- A change in the final design block or the last section affects its digest. Multiple draft edits retain their names in order.
- Invalid actors, impossible transitions, status drift, wrong pass references, blocking questions under lock and mismatched locks fail validation. Notes are not locked.
- `lib/dandori.dart` exports `Workflow`, `defaultWorkflow` and `DocumentCodec`. The default plan kind exposes the ordered sections and permits submit from draft to review.
- Replay uses the workflow for allowed states, actors, evidence, edits and lock effects. The codec computes locks for the sections the kind marks as locked, excluding Notes.

## Notes

Astra owns the locked tests in `test/integrity_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.

Astra also locks `test/workflow_test.dart` for the public workflow and codec contract. The same dispute rule applies.
