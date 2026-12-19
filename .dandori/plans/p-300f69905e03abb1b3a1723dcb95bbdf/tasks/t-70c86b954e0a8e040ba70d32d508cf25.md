---
format: 1
id: "t-70c86b954e0a8e040ba70d32d508cf25"
kind: "task"
status: "done"
summary: "Resolve a prior decision through a one-shot approval provider"
parent: "s-87d4308bdbcab2748d1555673ae72061"
depends: ["t-f4c156e21b1dc3be01be6f8e5b330841"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#approval","p-300f69905e03abb1b3a1723dcb95bbdf#workflow"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:10Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:41:24Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:30Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:15:25Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:15:30Z","reason":"Implemented approval_providers in fcaef1d and enabled test/approval_providers_test.dart; CI run https://github.com/sh1ny/dandori/actions/runs/50497318609 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"3e8c8e74118925eee3cc272065419a46eae0708dbc564ebd40b80fec72e3c4bb","structure":"5c90ce181e8e76d9daa88f82ed583aff13495d8b0a777a8e174f689846dc78a2","Work":"656ca444977b4f5da7b4ddd2c920affcf478bc9a3ec717d1221f938aff162611","Acceptance":"5e955d5e2a268e26c002b16882326334c7c7741e96e6c4168f5db1a956f4ed0d","Notes":"28b759568efda9733dd0e2a577296a4e572de0a04259065413cd27f5e31fd686"}
---
# Resolve a prior decision through a one-shot approval provider

## Work

Extend describe and approve, explicit grants and selector/reference parsing. Expose read-only approval request with advice and subject. Reuse bounded transport and fresh snapshot checks.

## Acceptance

- Both Orca and GitHub fixtures bind owner, item, transition, pass, locks and revision. Denial, mismatch, malformed input, changed configuration or stale snapshot never writes or falls back.
- Provider names are workflow data. Existing checks and actions still work.
- As part of this task remove only the pending tag from `test/approval_providers_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/approval_providers_test.dart` and supporting fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
