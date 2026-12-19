---
format: 1
id: "s-ee1501bee8d09146d691cd215fd11476"
kind: "story"
status: "done"
summary: "Submit a story and select its reviewers"
parent: "e-654068eb178b6ad957b778776c3a963a"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#candidate","p-300f69905e03abb1b3a1723dcb95bbdf#raises","p-300f69905e03abb1b3a1723dcb95bbdf#reviewers"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:49Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:14:42Z","reason":"Opus round 3 passed story s-ee1501be at 1b7c4f2; CI run 50508466328 green on all three platforms."}
seal: {"metadata":"62e39a63ede61367f461f08ee6dad05101f1f9981b3c0b253331148454e21bcd","structure":"33c6704525f7de79e8110a58bb8a22bcd9e4e47c689e9d49236fca5d6fda3603","Scenario":"acb79ae46b11eb5606629e7f1d3e060c6d3bcbea326036ef638596017d4c1525","Acceptance":"2736ff82f4081aa61698af0df46aefaac2d601713203062e0d3ff427d2d56fa6","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Submit a story and select its reviewers

## Scenario

An implementer submits committed work. A host sees why each reviewer is required and obtains the right pinned packet.

## Acceptance

- Read-only comparisons, ratings, diff signals and host additions select and freeze the roster.
- Only eligible stories enter review. Withdrawal preserves the floor.

## Notes

None.
