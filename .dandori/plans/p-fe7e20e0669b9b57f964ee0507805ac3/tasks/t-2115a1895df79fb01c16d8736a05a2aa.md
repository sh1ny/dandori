---
format: 2
id: "t-2115a1895df79fb01c16d8736a05a2aa"
kind: "task"
status: "done"
summary: "Windows limits count UTF-16 units including separators. No silent truncation or partial creates."
parent: "s-1de29d40307b0760514e5ab36631f158"
depends: ["t-29046d835cea454a6e1f15bb4f43b9ac"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:35Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:36:15Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:36:18Z","reason":"Implemented pure PathBudget and batch preflight across Windows, macOS and Linux; test/readable_paths_test.dart and test/readable_path_budgets_test.dart pass."}
complexity: "involved"
seal: {"metadata":"505bf807f16c6db4d9151a367ef1bd56c98cccffd5fb3ccb9bda970c7396b7cd","structure":"e44775b153e49222d51a4c38a8c6ed12b65ffdb614f32b33e1a5bc6e303d7a55","Triage":"e217c3af52c0ed8e551e2147b30a14e06333f843fa0949dee05e3f2965bee55b","Design detail":"695d8e74280887f9d8178b407d241266ca3afa1b8e8df14a0447ff47477c4d8a","Work":"ee6d3b6b47bfc6485aabb528ad0b3cd0547c5d48a610681dcbd455bec06ec496","Acceptance":"cee37754f141e83bd800d5878eaf65fd83a743ee375415034c53218e7e73bcf4","Notes":"0f3252b7b4c8cf139fd975fbf1fdcb0cb044bd6fe15db24f36843e08c5ee0116"}
---
# Preflight complete paths and Windows budgets

## Triage

components: yes | lib/src/store.dart:1009 | Coordinate lib/src/store.dart with the project snapshot.
state: yes | lib/src/store.dart:1009 | A deep checkout can fail halfway through release.
concurrency: no | lib/src/store.dart:1009 | Use immutable inputs.
boundary: yes | lib/src/store.dart:1009 | Windows limits count UTF-16 units including separators. No silent truncation or partial creates.
volume: no | lib/src/store.dart:1009 | Bound work by inventory size and ID length.
harm: yes | lib/src/store.dart:1009 | A deep checkout can fail halfway through release.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Check components and canonical absolute paths including temporary files, staging and reserved batch targets. Keep budget arithmetic pure and inject platform limits. Reject excess before publication.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Exercise component limits and a deep Windows checkout with a real safe legacy source.

## Work

Check components and canonical absolute paths including temporary files, staging and reserved batch targets. Keep budget arithmetic pure and inject platform limits. Reject excess before publication.

## Acceptance

- Windows limits count UTF-16 units including separators. No silent truncation or partial creates.
- Exercise component limits and a deep Windows checkout with a real safe legacy source.

## Notes

Baseline: test/readable_paths_test.dart. Follow the module boundaries and workflow independence in the accepted design.
