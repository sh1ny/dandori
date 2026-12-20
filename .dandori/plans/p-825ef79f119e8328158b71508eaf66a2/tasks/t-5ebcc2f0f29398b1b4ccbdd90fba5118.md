---
format: 2
id: "t-5ebcc2f0f29398b1b4ccbdd90fba5118"
kind: "task"
status: "done"
summary: "Preflight all roots and owned documents, serialize publishers and recover or remove only verified content."
parent: "s-310186284879f9e317417ddf84ab4050"
depends: ["t-a358113c49cc4c7b0712d3b11458f859"]
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification","p-825ef79f119e8328158b71508eaf66a2#installation","p-825ef79f119e8328158b71508eaf66a2#publication"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:10:15Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:18:35Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:27:55Z","reason":"Implemented workflow-independent setup --uninstall, project setup OS lock, strict receipt validation, and v2 setup journal recovery; verified CI green on run 50636899476 (56aa81d)."}
complexity: "complex"
seal: {"metadata":"1feda7b400e7f9d381957246b19a3c42a935022bb34a8fbdbfa254b78ed47419","structure":"463353785e64d399c57ac98fdd4cbc3f9dfd6862bf611ca83970e753b9772b50","Triage":"289c411bf10c0211ce34ad25502637b9817ea1245775c7a20a84177097b1974c","Design detail":"ab05c2b6d79fd72537f2c7ea7e2ee1e691dc6ae13515eb377d9d28c8891a78c1","Work":"47413d8f1bbc453eeabdbbae1a0abe08bc1003dd82a5a29c6a5e8a423ba08fdd","Acceptance":"789485b852a1b6be0966ee1bef76cde5282862d97010f6f1b0e40f8775233d50","Notes":"f1ae22d65ec68d0f5334aa6f2e325ca0049c626d7c85cfe24838bf2011383c7e"}
---
# Journal project publication and uninstall

## Triage

components: yes | lib/src/setup.dart:489 | Receipts and roots must agree.
state: yes | lib/src/setup.dart:489 | A journal survives partial publication.
concurrency: yes | lib/src/setup.dart:489 | Publishers and editors can overlap.
boundary: yes | lib/src/setup.dart:489 | Untrusted paths can alias user files.
volume: yes | lib/src/setup.dart:489 | Validate companions before any write.
harm: yes | lib/src/setup.dart:489 | A partial uninstall can destroy unrelated data.

## Design detail

context: Root-only recovery cannot cover shared project files.
decisions: Use a single operation plan for preview, apply and replay.
interactions: A project lock encloses preflight and publication, not interactive work.
state: Journal old and desired ownership, raw digests and operation before file changes.
limits: Bounded inputs, fixed targets, no recursive deletion of user directories.
verification: Interrupt publication at observable file events and verify resume versus drift refusal.

## Work

Implement project-wide --uninstall independent of workflow loading, dry-run reporting, safe staging, per-write rechecks, legacy recovery, and last-step receipt cleanup across both roots. Reject unsafe paths, companion edits, ambiguous ownership, stale journals and conflicting reruns. Preserve unowned files and account preferences. Forget stale missing roots; target them afresh only when requested.

## Acceptance

- Uninstall works even with missing or broken workflow and preserves foreign content, old empty files and directories with unrelated entries.
- No-op reruns write nothing. Detect local edits, invalid receipts and unsafe paths before any publication.
- Interrupted operations resume only matching pre/post states, not third states. Never silently overwrite concurrent changes.

## Notes

Baseline: test/prime_publication_test.dart. Follow the epic review and release gates.
