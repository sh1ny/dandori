---
format: 1
id: "t-de0e54c94a770986d5f56e9bdddc40c5"
kind: "task"
status: "done"
summary: "Load pinned step resources and ship them offline"
parent: "s-896c77be365303d72a0a610359e5ec60"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#skills","p-300f69905e03abb1b3a1723dcb95bbdf#reviewers","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:03Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:41:14Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:15Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:18:05Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:05:03Z","reason":"Implemented workflow_resources and shipped bundled skills; Opus passed s-896c77be at 2e7c7fb in round 2; CI run https://github.com/sh1ny/dandori/actions/runs/50495477986 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"dd9174be2f952ce990b0eabef096664c6092e6004b543aa0ceb2b3bd9c13ce7d","structure":"c67b8c41b1c228a19ab2ea85221fde6f5a038bc7904b3d64aba3c7c04483d8b6","Work":"177119b88fc00235c600c933943d2978c79c181855aaba4e7a2e57db25a42ad4","Acceptance":"d32df7bbb932234e0f2d351d97a11a5d7fc2c4b5d51449968a632b62fbd5c1e1","Notes":"11351ecb8a556889fcc79d4f0228476d444e4382a857ec0f2291016ca9875b67"}
---
# Load pinned step resources and ship them offline

## Work

Add ID-based skill definitions, named public resources, layer-relative resolution, strict pins and step bindings. Ship original skills for all specified steps and five reviewers next to the YAML. Bundle and check native parity.

## Acceptance

-  Reject unsafe paths, aliases, collisions, missing sources, mismatched names or digests and dangling final bindings. Append and replacement resolve from the supplying layer. Resource changes invalidate staged writes.
- Workflow data selects skills. No prompts in engine code or implicit installation.
- As part of this task remove only the pending tag from `test/workflow_resources_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/workflow_resources_test.dart` and supporting fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
