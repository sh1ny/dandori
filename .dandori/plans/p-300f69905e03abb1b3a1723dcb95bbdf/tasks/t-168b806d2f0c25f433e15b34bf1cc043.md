---
format: 1
id: "t-168b806d2f0c25f433e15b34bf1cc043"
kind: "task"
status: "done"
summary: "Compare immutable Git trees without a store lock"
parent: "s-ee1501bee8d09146d691cd215fd11476"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#candidate","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:15Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:36Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:15:55Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:20:05Z","reason":"Implemented LocalGitComparisonSource and enabled test/review_git_test.dart; CI run https://github.com/sh1ny/dandori/actions/runs/50497910427 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"fa8588a296940847e63baaa88b03b4a6c5b0cdfe2401c461e89329e73122de50","structure":"a51e47e17111e397947d1d3e72edc33c436687f17932a5bac6c144590eac9b2e","Work":"675627ee32410855b056252d095853b046d4b532b0d5d22382222d3b5877e674","Acceptance":"e4e821313794d9f94b4452b73516916d0d787db15fb946381ccadd948175c64b","Notes":"6457d82b5c724adffc638aa30c8f0d10a3dfc6b35a39518d04a9e86617a47b2b"}
---
# Compare immutable Git trees without a store lock

## Work

Expose an injected comparison source and local Git adapter. Read raw object trees, ancestry, modes and blobs without checkout hooks. Compute deterministic scoped digests, changed ranges and line metadata.

## Acceptance

- Record-only changes preserve the digest, actual workflow and code changes do not. Handle deletions, repeated lines, binary, links, submodules, missing objects and fixed base. Compare outside the lock and reject moving observations.
- The comparison adapter supplies facts, not default graph policy.
- As part of this task remove only the pending tag from `test/review_git_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_git_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
