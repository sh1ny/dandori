---
format: 2
id: "t-c54dd206d8a3f202abe956d1eb0ec8bb"
kind: "task"
status: "done"
summary: "Verify all 12 original roots, 155 children and arrivals by ID, Git blob and mode. Check passes and another preview is empty. Report evidence separately from lifecycle writes."
parent: "s-91dae5580fe192aa028368eadb537ddd"
depends: ["t-56a9276da3f447fba9d238991c41aefd"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history","p-fe7e20e0669b9b57f964ee0507805ac3#index"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:22Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:09:24Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:10:51Z","reason":"Migrated all 13 roots and 174 children (187 records, 213 ops) in exact-rename commit fcb6a22 (187 R100 renames, 0 non-exact, check OK, second dry-run 0 ops); test/readable_rollout_test.dart passes."}
complexity: "involved"
seal: {"metadata":"814afb6083982db02a234f1db170f6f4c4217e55f14bdfbce88d03ee660d24a4","structure":"6207d49d84ece38955d8b53837280a1e0347f15ef6c6f76a6e9f416825168000","Triage":"cbc76b0aecfb20ded572253257c959aec8f4eaa6472729b7e7405033230dc281","Design detail":"7b2b0e80a3e3aab1eb76395fd4c97e5ba66290c27e2552388a4c2ccc15f74501","Work":"10f3829b96cded4ae01ddbf11afbc3e3e809c60695964a12f6ec8d85257d747a","Acceptance":"2ad3b6bd9decf67c4f993945af9d155a6aa9e9696190276855485bd153c9997f","Notes":"9b90479db6b8edbf8a79cb343003eb021ec1e380653163f6c989cdf90cfc9ad0"}
---
# Migrate the merged checkout and document recovery

## Triage

components: yes | tool/test_target.dart:184 | Coordinate tool/test_target.dart with the project snapshot.
state: yes | tool/test_target.dart:184 | A late branch can restore old paths or leave a stale tracked index.
concurrency: yes | tool/test_target.dart:184 | Use the locked view or recheck after release.
boundary: yes | tool/test_target.dart:184 | Verify all 12 original roots, 155 children and arrivals by ID, Git blob and mode. Check passes and another preview is empty. Report evidence separately from lifecycle writes.
volume: yes | tool/test_target.dart:184 | Bound work by inventory size and ID length.
harm: yes | tool/test_target.dart:184 | A late branch can restore old paths or leave a stale tracked index.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Document backup, upgrade, older binary warnings, interruption and merge repair. Validate freshness on PR merge refs and main. Integrate parallel records including c-26e40107 per merge order. Use the upgraded CLI and a separate exact-rename commit.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Exercise a two-root rollout and rerun. Use operator evidence, never actual plans as test inputs.

## Work

Document backup, upgrade, older binary warnings, interruption and merge repair. Validate freshness on PR merge refs and main. Integrate parallel records including c-26e40107 per merge order. Use the upgraded CLI and a separate exact-rename commit.

## Acceptance

- Verify all 12 original roots, 155 children and arrivals by ID, Git blob and mode. Check passes and another preview is empty. Report evidence separately from lifecycle writes.
- Exercise a two-root rollout and rerun. Use operator evidence, never actual plans as test inputs.

## Notes

Baseline: test/readable_rollout_test.dart. Follow the module boundaries and workflow independence in the accepted design.
