---
format: 2
id: "t-a358113c49cc4c7b0712d3b11458f859"
kind: "task"
status: "done"
summary: "Install one marked block with checkout-local ownership and recognize shipped spans in receiptless clones."
parent: "s-310186284879f9e317417ddf84ab4050"
depends: ["t-d9d1cd0396bbc1f271f381d8a1841b59"]
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification","p-825ef79f119e8328158b71508eaf66a2#installation","p-825ef79f119e8328158b71508eaf66a2#publication"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:10:13Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:09:01Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:18:31Z","reason":"Implemented portable AGENTS.md block transform, catalog clone adoption, strict checkout-local .dandori-setup.json receipt, and pre-write conflict checks; verified CI green on run 50635937598 (d157616)."}
complexity: "complex"
seal: {"metadata":"998f0878b9590bf4babf41294c09da83947712be7d0cb89862135444c85c2c6c","structure":"838f8cdd8563aaef446ee57b0a057ef92ba52be7506cabcf0f916a79c17294da","Triage":"1f2b94bfc5f05278fe93c6c5753284d6a9532c1b9bdbf8ff36daa68503069319","Design detail":"9ba34d66d5b02187134550530e515750b73b42a39270f7becef8334f84a0d33f","Work":"026f9ea596e51945d57fdd5706e6faef4129dce5d54c7bfd0e6f00d3004adb63","Acceptance":"c688f8d5c40c1b622334154a436613ebeb32d0264f1844aef26c78f3a5384869","Notes":"b7149bc244f414410ed80e0e1372de011f1cdc796b68cc19ab8a2c6329e1f44a"}
---
# Manage portable project instructions

## Triage

components: yes | lib/src/setup.dart:394 | Every target shares one block.
state: yes | lib/src/setup.dart:394 | The receipt is checkout-local.
concurrency: yes | lib/src/setup.dart:394 | Inspect for drift before replacement.
boundary: yes | lib/src/setup.dart:394 | Preserve handwritten bytes.
volume: yes | lib/src/setup.dart:394 | Limit both input and output documents.
harm: yes | lib/src/setup.dart:394 | Ambiguous markers risk data loss.

## Design detail

context: Setup currently installs only skill files.
decisions: Use a private byte transform with normalized span fingerprint and raw preimage.
interactions: Preview adoption, insertion and replacement alongside target roots.
state: Keep local provenance separate from the catalog of shipped spans.
limits: 1 MiB before and after; retain BOM, outside bytes and current opening EOL.
verification: Compare exact fixtures after repeat installs, moved spans, clone adoption and invalid markers.

## Work

Extend setup planning and publication for AGENTS.md and root .dandori-setup.json without initializing a store. Validate ownership and all fixed paths before writing. Implement catalog recognition across versions and line endings, in-place upgrade and removal transform. Missing expected instruction blocks remain conflicts; advice 3.1 is not part of this change.

## Acceptance

- Every target installs the same pointer once; dry-run discloses the block and path without writes.
- A recognized CRLF clone works without a receipt; unknown, duplicate or deleted expected blocks fail before skill changes.
- An intact moved block keeps its position and every outside byte. No line-ending-only rewrite.

## Notes

Baseline: test/prime_block_test.dart. Follow the epic review and release gates.
