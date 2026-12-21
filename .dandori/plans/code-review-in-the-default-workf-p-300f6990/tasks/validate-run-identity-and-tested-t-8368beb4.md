---
format: 1
id: "t-8368beb4a3fea01f34ba318aaa5ffcc1"
kind: "task"
status: "done"
summary: "Validate run identity and tested ancestry before story closure"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-3405354eff2ea555ed8b2e72bfbaf7b4"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#finish","p-300f69905e03abb1b3a1723dcb95bbdf#candidate","p-300f69905e03abb1b3a1723dcb95bbdf#cycle"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:26Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:58Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:03:16Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:09:18Z","reason":"Implemented code review finish CI verification and verdict HEAD tree check in f4c1c5e; CI run 50508875811 green on all three platforms."}
seal: {"metadata":"abba495f95a5c0b1285c6ac434707d4f52f6afe8e02c1c9fad190891bddaefab","structure":"712038356ac183e78b4eceb16a6af2ed8bacb8e2629148e357bb95e68db32b9d","Work":"57767bf1723ca544e53afd861a85cc776d301818cb36cd8a709bb6c9a974726b","Acceptance":"682563dca5761a09bc98b113ea0a7e565c5a26992d326fdd88db7afd4f62920f","Notes":"6d3dadf14f2fc43aec10e5c8a5e7e5a5d8dbd044f9d16e86de4f5598e7f4ee67"}
---
# Validate run identity and tested ancestry before story closure

## Work

Require pass-bound successful HTTPS run evidence, candidate and tested identities, attempt and PR merge ancestry. Compare the observed tree, tested tree and PR head through the injected source. Persist and replay receipts offline.

## Acceptance

- Record-only descendants and equivalent PR merges qualify. Wrong second parent, incomplete Git, changed checkout, unrelated commit, stale pass and non-success cannot close. Live stories prevent epic finish.
- Use named guards, not default status or CI host branches in the engine.
- As part of this task remove only the pending tag from `test/review_finish_test.dart`, `test/review_git_finish_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_finish_test.dart`, `test/review_git_finish_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
