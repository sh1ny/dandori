---
format: 2
id: "t-a14aeb4ae6a7e18ab78aa1687609a55e"
kind: "task"
status: "done"
summary: "Keep readable siblings and the folder unchanged. Reject wrong ancestry, duplicates, unsafe occupants and orphan legacy directories."
parent: "s-91dae5580fe192aa028368eadb537ddd"
depends: ["t-f4b8c5be53c77a70a6d48bab76af4dd6"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history","p-fe7e20e0669b9b57f964ee0507805ac3#index"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:16Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:09:07Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:09:10Z","reason":"Implemented mixed-layout legacy child recovery under readable roots while rejecting duplicates, foreign children and orphan legacy folders; test/readable_merge_test.dart passes."}
complexity: "complex"
seal: {"metadata":"6d85c44a4b4b42cf510118aff691632e1b9072c0794f0f1f3f46b441c3c11ff6","structure":"cf531847453cf2bc36cca9ef6452f67617c11f46576a0a5cf87ff7dab9fc3268","Triage":"815c931329064e6655890dc9d88fc988fabd909c7d652d7521c34f07d963d2c7","Design detail":"98cdab64dea0aec3252a957cf37195b4219521318b386452fa6247d3f2abfaff","Work":"6f28116c2af460d8cf988bd2a4676e43c68e058a7ab2ed0f28870f312b6b6daf","Acceptance":"61627a82a06b4275e7304de169a1aa6f47534ee49055a83065b200e842742f57","Notes":"9a23c32455b903ff2a74971c1b2a1ddaace4c051a950be22dad72be63ce54648"}
---
# Recover legacy children moved by Git

## Triage

components: yes | lib/src/store.dart:785 | Coordinate lib/src/store.dart with the project snapshot.
state: yes | lib/src/store.dart:785 | Git directory rename detection can place a new legacy child beside migrated siblings.
concurrency: yes | lib/src/store.dart:785 | Use the locked view or recheck after release.
boundary: yes | lib/src/store.dart:785 | Keep readable siblings and the folder unchanged. Reject wrong ancestry, duplicates, unsafe occupants and orphan legacy directories.
volume: yes | lib/src/store.dart:785 | Bound work by inventory size and ID length.
harm: yes | lib/src/store.dart:785 | Git directory rename detection can place a new legacy child beside migrated siblings.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Apply review advice 3.1. Normal writes reject mixed roots. Only migrate-store may normalize uniquely validated full-ID children in the proper kind directory of an already readable root. Preview each rename, preflight as a batch, resume remaining moves and refresh the index.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Model the merged directory with one arriving legacy child. Verify preview, apply and idempotence.

## Work

Apply review advice 3.1. Normal writes reject mixed roots. Only migrate-store may normalize uniquely validated full-ID children in the proper kind directory of an already readable root. Preview each rename, preflight as a batch, resume remaining moves and refresh the index.

## Acceptance

- Keep readable siblings and the folder unchanged. Reject wrong ancestry, duplicates, unsafe occupants and orphan legacy directories.
- Model the merged directory with one arriving legacy child. Verify preview, apply and idempotence.

## Notes

Baseline: test/readable_merge_test.dart. Follow the module boundaries and workflow independence in the accepted design.
