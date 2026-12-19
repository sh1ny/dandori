---
format: 1
id: "t-537c7f09f90bb4f5a730a299179ca5c1"
kind: "task"
status: "dropped"
summary: "Validate run identity and tested ancestry before story closure"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-d347f9de487843a8777f6ce8728b8359"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#finish","p-300f69905e03abb1b3a1723dcb95bbdf#candidate","p-300f69905e03abb1b3a1723dcb95bbdf#cycle"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:30Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T12:39:18Z","reason":"Owner chose on Orca item 554 to drop and recreate this task so its dependencies match what its tests need (breakdown review round 1); Ormy records it for the owner."}
seal: {"metadata":"e5f898524793f45327e738b922d7859fabd437574f26229a836713d86074667e","structure":"712038356ac183e78b4eceb16a6af2ed8bacb8e2629148e357bb95e68db32b9d","Work":"57767bf1723ca544e53afd861a85cc776d301818cb36cd8a709bb6c9a974726b","Acceptance":"9cb289c89f8811fde16ac940591436cc781f2c0aea7d52decedeaacd5c379f8d","Notes":"f8e15e0ae804f16e3a903e7217e5471f04856d3e4c284c20f7c600c128508f3b"}
---
# Validate run identity and tested ancestry before story closure

## Work

Require pass-bound successful HTTPS run evidence, candidate and tested identities, attempt and PR merge ancestry. Compare the observed tree, tested tree and PR head through the injected source. Persist and replay receipts offline.

## Acceptance

- Record-only descendants and equivalent PR merges qualify. Wrong second parent, incomplete Git, changed checkout, unrelated commit, stale pass and non-success cannot close. Live stories prevent epic finish.
- Use named guards, not default status or CI host branches in the engine.

## Notes

Astra locks `test/review_finish_test.dart`, `test/review_git_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
