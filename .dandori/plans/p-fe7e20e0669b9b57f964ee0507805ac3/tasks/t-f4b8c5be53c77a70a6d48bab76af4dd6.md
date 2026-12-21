---
format: 2
id: "t-f4b8c5be53c77a70a6d48bab76af4dd6"
kind: "task"
status: "open"
summary: "Every legal prefix converges to the same uniform directory. Invalid staging or occupied targets fail closed."
parent: "s-91dae5580fe192aa028368eadb537ddd"
depends: ["t-2276fb8d4574e21d2bcf2dee98359bae"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history","p-fe7e20e0669b9b57f964ee0507805ac3#index"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:13Z"}
complexity: "complex"
seal: {"metadata":"4e04fa987b37f606b7a8e785c7a1cbdfcf59114af6ebe4721b1033a49bf81e42","structure":"548d3c894244e4a8ce686a860746cf7ebb9c3cc5416c0cb5a9b23f7c0d73cda4","Triage":"3ba5e9e3b2dcf1c50e4648e03a10eb024c086e79cfc5135753459f55ab854e4b","Design detail":"b8dff0b1d3d5c8e3fc53f3ff2b38133bd8c3255b6ba4f60a32b9fc396afbefa1","Work":"1375096c19bad9d973459b04c65f093145cff8c6707e35c7bd36cd6871402557","Acceptance":"a6bb8886f65e9928a2e46946cb0692cbe80ca2b7cc471dc06e5463477db6e091","Notes":"24fff375bcb47381849aade3f7e7011a31b2228e138fcae71eacfc85c8192493"}
---
# Publish staged roots and resume interrupted renames

## Triage

components: yes | lib/src/store.dart:367 | Coordinate lib/src/store.dart with the project snapshot.
state: yes | lib/src/store.dart:367 | A restart can discard work or publish a partial root.
concurrency: yes | lib/src/store.dart:367 | Use the locked view or recheck after release.
boundary: yes | lib/src/store.dart:367 | Every legal prefix converges to the same uniform directory. Invalid staging or occupied targets fail closed.
volume: yes | lib/src/store.dart:367 | Bound work by inventory size and ID length.
harm: yes | lib/src/store.dart:367 | A restart can discard work or publish a partial root.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Recognize only one legal .moving- prefix. Reserve paths and revalidate configuration, inventory and containment before renaming. Stop on uncertainty. Reopen each prefix, keep ID reads available and block ordinary writes through publication.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Construct each durable prefix independently, reopen it and compare final raw bytes and no-op retry.

## Work

Recognize only one legal .moving- prefix. Reserve paths and revalidate configuration, inventory and containment before renaming. Stop on uncertainty. Reopen each prefix, keep ID reads available and block ordinary writes through publication.

## Acceptance

- Every legal prefix converges to the same uniform directory. Invalid staging or occupied targets fail closed.
- Construct each durable prefix independently, reopen it and compare final raw bytes and no-op retry.

## Notes

Baseline: test/readable_resume_test.dart. Follow the module boundaries and workflow independence in the accepted design.
