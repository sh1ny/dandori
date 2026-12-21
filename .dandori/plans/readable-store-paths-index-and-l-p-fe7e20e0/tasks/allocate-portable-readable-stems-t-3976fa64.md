---
format: 2
id: "t-3976fa647131425326fdb8ad0975fcfc"
kind: "task"
status: "done"
summary: "Punctuation, long titles, non-ASCII input and shared prefixes yield safe stable paths."
parent: "s-1de29d40307b0760514e5ab36631f158"
depends: []
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:26Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:20:08Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:36:02Z","reason":"Implemented readable stem allocation and collision extension in lib/src/store_layout.dart and lib/src/store.dart; test/readable_names_test.dart passes."}
complexity: "involved"
seal: {"metadata":"5ddd9c4d79667443ed002fea2173744beeb672c36933d0147054280ce4e71ff9","structure":"6f86d393ef694808dca6414002e7a82c6bbf0a0da0327d56328a598a03ea0bcc","Triage":"ce348a1a298099a440868554980dfaa2bd7cce36906d13e7cc35e85a696c70ff","Design detail":"534d997d3e21aff498d4c2fdc4f13f03bdf6ba055798d01cb78e16611654bcf0","Work":"2a9db7b44556b6f1b8741698856e8813bb60b687ffa7d5c08192a90cdbab0a9e","Acceptance":"d2f30789beff4a5e68ecda57b71de09670989fcaca6920946ae43f4bd2778b2f","Notes":"e5e5d62bc6556a71c343027ee471c2dcbe29b71cba761ba58550fe04906b790c"}
---
# Allocate portable readable stems

## Triage

components: yes | lib/src/store.dart:946 | Coordinate lib/src/store.dart with the project snapshot.
state: yes | lib/src/store.dart:946 | A title can escape a folder or displace another record.
concurrency: no | lib/src/store.dart:946 | Use immutable inputs.
boundary: yes | lib/src/store.dart:946 | Punctuation, long titles, non-ASCII input and shared prefixes yield safe stable paths.
volume: no | lib/src/store.dart:946 | Bound work by inventory size and ID length.
harm: yes | lib/src/store.dart:946 | A title can escape a folder or displace another record.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Normalize titles and reserve stems per directory in full-ID order. Keep the ASCII item fallback and extend colliding ID suffixes without renaming earlier records.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Exercise root allocation and replacement with fixed IDs and exact expected basenames.

## Work

Normalize titles and reserve stems per directory in full-ID order. Keep the ASCII item fallback and extend colliding ID suffixes without renaming earlier records.

## Acceptance

- Punctuation, long titles, non-ASCII input and shared prefixes yield safe stable paths.
- Exercise root allocation and replacement with fixed IDs and exact expected basenames.

## Notes

Baseline: test/readable_names_test.dart. Follow the module boundaries and workflow independence in the accepted design.
