---
format: 2
id: "t-cfa85ad0f2d6bac791dd9a366274894b"
kind: "task"
status: "done"
summary: "Check reconstruction before publishing the parent"
parent: "s-5df65c2fa3ebf818a39be6f6879fab6b"
depends: ["t-db024af50f626b414fbb42425471c15a"]
design: ["p-a732f2166ec53a5d400c230b04f2ad39#context","p-a732f2166ec53a5d400c230b04f2ad39#decisions","p-a732f2166ec53a5d400c230b04f2ad39#modules","p-a732f2166ec53a5d400c230b04f2ad39#interactions","p-a732f2166ec53a5d400c230b04f2ad39#state","p-a732f2166ec53a5d400c230b04f2ad39#changes","p-a732f2166ec53a5d400c230b04f2ad39#locks","p-a732f2166ec53a5d400c230b04f2ad39#limits","p-a732f2166ec53a5d400c230b04f2ad39#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:07:59Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:24:02Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T17:14:08Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T17:21:23Z","reason":"Commit 87cc763. seam_release_publication_test.dart passes 16 of 16, seam_release_production_test.dart 27 of 27, seam_release_limits_test.dart 36 of 36, seam_release_target_test.dart 26 of 26 and seam_review_imports_test.dart 5 of 5. CI run 51820464440 passes on Ubuntu and Windows. Its macOS job is still waiting for a runner."}
complexity: "complex"
seal: {"metadata":"569aa7968bfa636f276e776d5dbf1a080d31ee888926e30511d42305ebe0cfd1","structure":"e93c21421740379d50587e9b2a8fcd06b9c332755e5004a129eb60daaeda5938","Triage":"c8d0be730afb352b7f011db12ef207cac934a22b29e95a66f2f8667f2466297e","Design detail":"54d3cb7367ce4593dfbb3261d646ad599bd08240bd89a527cd8d6545da019d5b","Work":"1b8e0ac3dd5499131f798c9016e90479704a18f7dca48caea74c52aacb1d1ffb","Acceptance":"4aa960405c74def63dae99c3402cdcd5197fe99a6287760b966846a77db45683","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Check reconstruction before publishing the parent

## Triage

components: yes | lib/src/engine.dart:3214 | All three paths must agree.
state: yes | lib/src/guarded_commit.dart:371 | Validate the candidate before reconstruction.
concurrency: yes | lib/src/engine.dart:3933 | Confirmation needs fresh inputs.
boundary: yes | lib/src/engine.dart:3575 | A handler can compete for evidence.
volume: yes | lib/src/release.dart:445 | Reconstruct only the proposed batch.
harm: yes | lib/src/guarded_commit.dart:1280 | Writing an unrecoverable parent loses work.

## Design detail

context: p-a732f2166ec53a5d400c230b04f2ad39#context
decisions: p-a732f2166ec53a5d400c230b04f2ad39#decisions
interactions: p-a732f2166ec53a5d400c230b04f2ad39#interactions
state: p-a732f2166ec53a5d400c230b04f2ad39#state
limits: p-a732f2166ec53a5d400c230b04f2ad39#limits
verification: p-a732f2166ec53a5d400c230b04f2ad39#verification

## Work

Replace engine counting in fast, preview and fresh paths. Check the bound key once after merging outputs. Run normal candidate validation first, then reconstruct without proposed children before any write. Convert throws building that view or reconstructing to record.format at the bound key. Before first code review of this story repeat the 392 pairs and the store fixes outside the test tree with the real keys. In test/seam_review_imports_test.dart only, apply Design#locks lines 45, 104 and 119:

```diff
-  ('src/engine.dart', _triage),
-  'src/engine.dart': "import 'release.dart'; export 'triage.dart'; import 'guarded_commit.dart';",
+  'src/engine.dart': "import 'release.dart'; import 'guarded_commit.dart';",
-  test('core uses exactly the eight remaining direct exceptions', () {
+  test('core uses exactly the seven remaining direct exceptions', () {
```

## Acceptance

- Only a present competing value refuses. Keep absent optional evidence, ordinary errors and preview behavior. A mismatched batch or reconstruction failure writes nothing. Document Design#changes 4-5 and the sourceAuthor limit.
- Core counts the supplied drafts, not rated bullets. The exact seven pairs remain. Preserve JSON order, lock and history bytes and parent-first publication. Use the neutral child warning.

## Notes

None.
