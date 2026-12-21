---
format: 2
id: "t-29046d835cea454a6e1f15bb4f43b9ac"
kind: "task"
status: "done"
summary: "Full IDs and unique prefixes work independently of slug and directory order. Duplicate and mismatched records fail validation."
parent: "s-1de29d40307b0760514e5ab36631f158"
depends: ["t-3976fa647131425326fdb8ad0975fcfc"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:31Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:36:07Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:36:10Z","reason":"Implemented dual-layout discovery by decoded ID, logical root membership, case-alias and symlink/junction checks; test/readable_lookup_test.dart and test/readable_unsafe_entries_test.dart pass."}
complexity: "complex"
seal: {"metadata":"baa597f54787858cceb81818fc4037be6986a5026617b0e2a7f1a570f8661ecf","structure":"3892dd270405d582ad454344b420cc67804ed1d8cfc575822285008ad8801e18","Triage":"127475e9d9fcfa3d2d9783c78052327b219b49c8c0f5fdaab97cb20d96f0523f","Design detail":"ff3e904bf998ce9a572f4fcb4a9964b1d66aaf425aa86495022e794dd0bc3294","Work":"6e93e3a1f965177a7d2cf9ec18d358f7f2abdf28974d060feee3739b817227c1","Acceptance":"599015685acf0b5688ff5e943d9ebb6b7adcbe7bc3c8c64f84224d4ef80e2465","Notes":"3668d0fe9a8c09e48d90a5b5a1ac8ea3e05d5485437b40428ab1130c15f0db64"}
---
# Discover both layouts by decoded ID

## Triage

components: yes | lib/src/store.dart:484 | Coordinate lib/src/store.dart with the project snapshot.
state: yes | lib/src/store.dart:484 | A second file can masquerade as an existing item.
concurrency: yes | lib/src/store.dart:484 | Use the locked view or recheck after release.
boundary: yes | lib/src/store.dart:484 | Full IDs and unique prefixes work independently of slug and directory order. Duplicate and mismatched records fail validation.
volume: yes | lib/src/store.dart:484 | Bound work by inventory size and ID length.
harm: yes | lib/src/store.dart:484 | A second file can masquerade as an existing item.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Read root files before children, validate actual kind and ancestry and preserve graph order. Diagnose duplicate IDs, wrong suffixes, misplaced records and unsafe entries without selecting a winner.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Open hand-built readable trees and test show, list and invalid placement.

## Work

Read root files before children, validate actual kind and ancestry and preserve graph order. Diagnose duplicate IDs, wrong suffixes, misplaced records and unsafe entries without selecting a winner.

## Acceptance

- Full IDs and unique prefixes work independently of slug and directory order. Duplicate and mismatched records fail validation.
- Open hand-built readable trees and test show, list and invalid placement.

## Notes

Baseline: test/readable_lookup_test.dart. Follow the module boundaries and workflow independence in the accepted design.
