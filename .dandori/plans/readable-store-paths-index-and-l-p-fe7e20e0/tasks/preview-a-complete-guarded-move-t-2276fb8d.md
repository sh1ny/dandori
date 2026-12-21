---
format: 2
id: "t-2276fb8d4574e21d2bcf2dee98359bae"
kind: "task"
status: "done"
summary: "Preview is repeatable and non-mutating. Invalid, pending and unimported inputs cannot publish."
parent: "s-91dae5580fe192aa028368eadb537ddd"
depends: ["t-e15816892d085f8962a24254c714c1bd"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history","p-fe7e20e0669b9b57f964ee0507805ac3#index"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:10Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:08:53Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:08:55Z","reason":"Implemented pure move planner and guarded migrate-store preview; test/readable_preview_test.dart passes."}
complexity: "complex"
seal: {"metadata":"3fa54637ca50704bbc566142755851ffa6961ba5d5e2128a75ea8cc53456d974","structure":"bc6565cc3e69d732b2cc683154de7cf8c69703b4690beeb166e2396177f29927","Triage":"be763bc1b7a194720a128445ba44bdae83e006c6cf3ff12b3274b6c71bce68d6","Design detail":"8169c9003639e6452858988e29c1665d33a40df02d89537c930f2e2253969be3","Work":"34fec3da98f1d793e41cd14b8394b6715fe5af9ed23ae11b567f4b24da63b191","Acceptance":"72afcf2cac528012898aa74acf644b6f7bcd77b8866f006fce5ad9a53d895e2a","Notes":"f01ddc737851c12027f1ed5ff4bbb16cf52ce3a9361c08a6b3dd7e9ff8ef3f7d"}
---
# Preview a complete guarded move inventory

## Triage

components: yes | lib/src/guarded_commit.dart:968 | Coordinate lib/src/guarded_commit.dart with the project snapshot.
state: yes | lib/src/guarded_commit.dart:968 | A partial preview can hide writes or repairs.
concurrency: yes | lib/src/guarded_commit.dart:968 | Use the locked view or recheck after release.
boundary: yes | lib/src/guarded_commit.dart:968 | Preview is repeatable and non-mutating. Invalid, pending and unimported inputs cannot publish.
volume: yes | lib/src/guarded_commit.dart:968 | Bound work by inventory size and ID length.
harm: yes | lib/src/guarded_commit.dart:968 | A partial preview can hide writes or repairs.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Add migrate-store and a narrow optional locked maintenance capability. Plan moves from raw identities and configuration in a pure planner. Include staging and final paths, index action and every mapping in JSON and plain output. Suppress sweeps and repair.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Compare full source and final paths, IDs and inventories on two previews.

## Work

Add migrate-store and a narrow optional locked maintenance capability. Plan moves from raw identities and configuration in a pure planner. Include staging and final paths, index action and every mapping in JSON and plain output. Suppress sweeps and repair.

## Acceptance

- Preview is repeatable and non-mutating. Invalid, pending and unimported inputs cannot publish.
- Compare full source and final paths, IDs and inventories on two previews.

## Notes

Baseline: test/readable_preview_test.dart. Follow the module boundaries and workflow independence in the accepted design.
