---
format: 2
id: "t-e821a658b74d52998e30b0a51819385a"
kind: "task"
status: "done"
summary: "Record and index commits do not change reviewed trees. Workflow and lookalike files still invalidate a verdict."
parent: "s-11cf5a0be2baceadb83a9fffbf561472"
depends: ["t-a71219968d348463f535bb30bf133933"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#index","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:48Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:52:31Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:52:33Z","reason":"Excluded exact .dandori/INDEX.md in lib/src/comparison_scope.dart; test/readable_scope_test.dart and test/readable_index_faults_test.dart pass."}
complexity: "involved"
seal: {"metadata":"5790fc7ab9681997686fab6b61c8251c57e9bc020029cb8ec7e0d716b756b3eb","structure":"243c85399fadf13c57658409e5d97e3107db46627cd66da502643db6803bace2","Triage":"6e379d3391f412dec6d7a4e37e6e197a54868001794f1197ef6743588fe5bd1d","Design detail":"8975d70c9bc6450c5be459cd6eba086f94b89f37e98fa89e8d32756b2b434b54","Work":"47ec76582bef0e288437cf10c12fdbe65ef8d8c83b239c8ef40a6c1c577cb802","Acceptance":"0b0a0fe50c79c87557ad53ffbf270531e356c1aa3fd1ade4b9b5554036bf0ab8","Notes":"bb1cad778c376bc4353283bf8acca1f34fe34328c7709b7ba27df5adedb4e79a"}
---
# Exclude the generated index from reviewed trees

## Triage

components: yes | lib/src/comparison_scope.dart:59 | Coordinate lib/src/comparison_scope.dart with the project snapshot.
state: yes | lib/src/comparison_scope.dart:59 | An index update can invalidate the reviewed candidate.
concurrency: yes | lib/src/comparison_scope.dart:59 | Use the locked view or recheck after release.
boundary: yes | lib/src/comparison_scope.dart:59 | Record and index commits do not change reviewed trees. Workflow and lookalike files still invalidate a verdict.
volume: no | lib/src/comparison_scope.dart:59 | Bound work by inventory size and ID length.
harm: yes | lib/src/comparison_scope.dart:59 | An index update can invalidate the reviewed candidate.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Extend the shared exclusion by exactly .dandori/INDEX.md. Keep checkout validation strict. Check diffs, signals, candidate, verdict and finish including PR merges.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Use in-memory Git trees and replay historical verdicts.

## Work

Extend the shared exclusion by exactly .dandori/INDEX.md. Keep checkout validation strict. Check diffs, signals, candidate, verdict and finish including PR merges.

## Acceptance

- Record and index commits do not change reviewed trees. Workflow and lookalike files still invalidate a verdict.
- Use in-memory Git trees and replay historical verdicts.

## Notes

Baseline: test/readable_scope_test.dart. Follow the module boundaries and workflow independence in the accepted design.
