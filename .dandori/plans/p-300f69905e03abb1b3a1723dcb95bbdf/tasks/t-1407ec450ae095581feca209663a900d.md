---
format: 1
id: "t-1407ec450ae095581feca209663a900d"
kind: "task"
status: "done"
summary: "Validate triage and lock the format 3 design"
parent: "s-3bd27973aa2e2e1b7374d8b5e40f7796"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#levels","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:00Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:09Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:00:24Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:11:46Z","reason":"Implemented plan format 3 triage schema, loader, codec, discovery output, and enabled test/design_triage_test.dart; CI run https://github.com/sh1ny/dandori/actions/runs/50491257843 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"fea0f2ffc54890b975229983a6b33c499c1fafc2f2d311fdd279d0d6092bd7f8","structure":"35012a67d39ee5f438842f036e41b3d85f9a43e2b8d99664c8876a3b5bfbf71f","Work":"a857d8618e3ac10a5f9fa47603d0925f2f88efed76e17914df8514c401ed5934","Acceptance":"6776336bbe95fab0409b8987a71fa54b2fc2cc4f33b846a377a76086b50ffe6a","Notes":"a7e1808bfd88ef3bc035b6596e708e605380ac16452360c34f714eee07b2fb99"}
---
# Validate triage and lock the format 3 design

## Work

Declare the six trigger rows, levels and design profiles in YAML. Extend strict public loading, format validation and plan review through locked snapshots. Keep creation selectable by patch until cutover.

## Acceptance

- All no permits light; yes or unsure requires full detail. Invalid rows, missing blocks, partial edits and invalid imports fail without writes. Risk and triage survive diff, pass, locks and replay.
- Use declared roles and handlers, not engine checks for default IDs. Preserve older plan formats.
- As part of this task remove only the pending tag from `test/design_triage_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/design_triage_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
