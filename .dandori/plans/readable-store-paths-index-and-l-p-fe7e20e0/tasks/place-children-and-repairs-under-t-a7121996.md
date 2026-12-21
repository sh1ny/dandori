---
format: 2
id: "t-a71219968d348463f535bb30bf133933"
kind: "task"
status: "done"
summary: "Nested creates and repaired releases preserve siblings, receipts and the active layout."
parent: "s-1de29d40307b0760514e5ab36631f158"
depends: ["t-2115a1895df79fb01c16d8736a05a2aa"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:39Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:36:23Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:36:26Z","reason":"Implemented layout-inheriting child creation and release repair plus unlocked test fixture updates; test/readable_children_test.dart and test/guard_prefix_test.dart pass."}
complexity: "complex"
seal: {"metadata":"b1544d7c8b71758404095376ca569d24c52a1a22a7c818ed8a139745259c47e6","structure":"e5bc02a284d8b804fce32cf5f975a0b5cd4fc1890305102174753ebfcf023bdf","Triage":"c3518e4563f119bd85a8a0186c50fc95bfc89c82acabd9494976e8b35f639f53","Design detail":"f1bc262d787dcb740e0bb52f7aaac3fb56952f030443fad1b70c1eb5387ee8b6","Work":"8e5b5ac2526a4bbc41698166b7aba0c660c6b40fb4bf653ea80f621bfc0c735c","Acceptance":"0707da25fe7e1ad360e3220024ebd7bc8ea55e802155e8795633a0daf509ffca","Notes":"446e5822b757efa82efff78e57cf868791bf728519f35cee2d0a4839bec32419"}
---
# Place children and repairs under their actual root

## Triage

components: yes | lib/src/guarded_commit.dart:799 | Coordinate lib/src/guarded_commit.dart with the project snapshot.
state: yes | lib/src/guarded_commit.dart:799 | Repair can put a child under a second root.
concurrency: yes | lib/src/guarded_commit.dart:799 | Use the locked view or recheck after release.
boundary: yes | lib/src/guarded_commit.dart:799 | Nested creates and repaired releases preserve siblings, receipts and the active layout.
volume: no | lib/src/guarded_commit.dart:799 | Bound work by inventory size and ID length.
harm: yes | lib/src/guarded_commit.dart:799 | Repair can put a child under a second root.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Resolve fresh root locations after reacquisition. Preflight generated batches, keep legacy children under legacy roots and use readable names under new roots. Update the five unlocked fixtures in Design#limits without changing protected tests.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Use nested parents and a missing released child. Keep guard_prefix_test.dart unchanged.

## Work

Resolve fresh root locations after reacquisition. Preflight generated batches, keep legacy children under legacy roots and use readable names under new roots. Update the five unlocked fixtures in Design#limits without changing protected tests.

## Acceptance

- Nested creates and repaired releases preserve siblings, receipts and the active layout.
- Use nested parents and a missing released child. Keep guard_prefix_test.dart unchanged.

## Notes

Baseline: test/readable_children_test.dart. Follow the module boundaries and workflow independence in the accepted design.
