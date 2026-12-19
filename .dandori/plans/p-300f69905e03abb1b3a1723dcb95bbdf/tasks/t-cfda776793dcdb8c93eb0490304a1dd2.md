---
format: 1
id: "t-cfda776793dcdb8c93eb0490304a1dd2"
kind: "task"
status: "done"
summary: "Compile reviewer skills and selection policies"
parent: "s-ee1501bee8d09146d691cd215fd11476"
depends: ["t-de0e54c94a770986d5f56e9bdddc40c5"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#reviewers","p-300f69905e03abb1b3a1723dcb95bbdf#raises","p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#skills"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:17Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:41:26Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:39Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:17:51Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:38:10Z","reason":"Implemented code review policy schema, reviewers, raise rules, and story-v2 transitions in 2867ff1; CI run 50499749703 green on all three platforms."}
seal: {"metadata":"658950dc042ed4f34fb2ca6f63be73580cb13a14207719f2bcd349ddb27467c5","structure":"2f9af0fb629d2279e5ead246568f90287d255cb348e403eec44db8fb7a5c990c","Work":"b491e94b956d86a8f7f7408c5c5deeab72fd785a2b0d097dc7a5737061d30689","Acceptance":"44c6367a1d1912107d1d5c626f440a44df13cecb9545829f40ada9447531ed25","Notes":"1a739a8f7c3d5c1d1900ad333a72d2da6fc0221a0dd65a80a1fd4eea2f4cbecf"}
---
# Compile reviewer skills and selection policies

## Work

Validate attachments, conditions, step modes, round routing and raise rules in the composed workflow. Bind the shipped roles to five skills. Declare story format 2 and its bounded step graph without changing createFormat yet.

## Acceptance

- Reject bad IDs, ranks, bindings, missing floor, invalid routes or unbounded returns. Allow team additions, replacements and removals. An unrelated workflow needs no reviewer definitions.
- Use named handlers and ID patching, never hard-code the five roles or statuses in the engine.
- As part of this task remove only the pending tag from `test/review_policy_test.dart`, `test/review_bindings_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_policy_test.dart`, `test/review_bindings_test.dart` and supporting fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
