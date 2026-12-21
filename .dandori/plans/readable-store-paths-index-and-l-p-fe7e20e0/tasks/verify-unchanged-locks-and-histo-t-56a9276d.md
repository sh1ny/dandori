---
format: 2
id: "t-56a9276da3f447fba9d238991c41aefd"
kind: "task"
status: "done"
summary: "Raw bytes, test grants, lock proofs and replay outcomes survive migration across both root kinds."
parent: "s-91dae5580fe192aa028368eadb537ddd"
depends: ["t-a14aeb4ae6a7e18ab78aa1687609a55e"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history","p-fe7e20e0669b9b57f964ee0507805ac3#index"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:19Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:09:15Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:09:18Z","reason":"Implemented post-move reopen verification of raw digests, revisions, parentage and paths; test/readable_evidence_test.dart passes."}
complexity: "complex"
seal: {"metadata":"1875948dd99c6264214e544bfc38e686f88ebf6077162fdc45b24f652a91d985","structure":"aede589f1500247c92cbeef1594b4d8784c3636edb1684025845e2fb9d2839b7","Triage":"fb81188d240667ccdc842748ddc8379e6f743d9cae3d7b8083e8929fcf04a6c9","Design detail":"1e5d468c7ce60d24d3e10261258aecaa050f7053407c39b81e99de46144758a5","Work":"5e4535f4daf9364bb2085138ece8d05d44ecf560255154ba84bdf65206742957","Acceptance":"6563a638b4e0e8e60a977c16b6d3d900a00d1160c6c830c11aab3123262873b9","Notes":"a09167f5504afd1ed0d1d47922e851df8d78a2991a1ed4b70acd58b77323768c"}
---
# Verify unchanged locks and historical evidence

## Triage

components: yes | lib/src/test_lock.dart:753 | Coordinate lib/src/test_lock.dart with the project snapshot.
state: yes | lib/src/test_lock.dart:753 | Line normalization or repinning can destroy review evidence.
concurrency: yes | lib/src/test_lock.dart:753 | Use the locked view or recheck after release.
boundary: yes | lib/src/test_lock.dart:753 | Raw bytes, test grants, lock proofs and replay outcomes survive migration across both root kinds.
volume: yes | lib/src/test_lock.dart:753 | Bound work by inventory size and ID length.
harm: yes | lib/src/test_lock.dart:753 | Line normalization or repinning can destroy review evidence.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Reopen before publishing the index. Verify raw digests, membership, modes, revisions and parentage. Keep historical paths literal at the original commit. Exercise an actual sealed lock receipt and release history.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Compare CRLF and LF records by ID before and after and replay without redirecting old Git paths.

## Work

Reopen before publishing the index. Verify raw digests, membership, modes, revisions and parentage. Keep historical paths literal at the original commit. Exercise an actual sealed lock receipt and release history.

## Acceptance

- Raw bytes, test grants, lock proofs and replay outcomes survive migration across both root kinds.
- Compare CRLF and LF records by ID before and after and replay without redirecting old Git paths.

## Notes

Baseline: test/readable_evidence_test.dart. Follow the module boundaries and workflow independence in the accepted design.
