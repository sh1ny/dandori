---
format: 1
id: "t-610dd1ee0b280384344e41bac27c8b1b"
kind: "task"
status: "done"
summary: "Freeze story scope and compute monotone review coverage"
parent: "s-ee1501bee8d09146d691cd215fd11476"
depends: ["t-168b806d2f0c25f433e15b34bf1cc043","t-cfda776793dcdb8c93eb0490304a1dd2","t-2b7ac0809974d426f51fb716200cad35"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#candidate","p-300f69905e03abb1b3a1723dcb95bbdf#raises","p-300f69905e03abb1b3a1723dcb95bbdf#levels","p-300f69905e03abb1b3a1723dcb95bbdf#reviewers","p-300f69905e03abb1b3a1723dcb95bbdf#cycle"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:20Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:41:29Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:42Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:51:12Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T15:06:49Z","reason":"Implemented code review submission, Git tree comparison, raise rules, and reviewer selection in b2e3b62; CI run 50502471460 green on all three platforms."}
seal: {"metadata":"44967a7cf473f9aa7aa7eaaa7527d48fa31dcbb276f82d2798fbb8a33295e9fc","structure":"3ce540107d927621d314dc352533bd0c315f0e3302a7e2e7b673777389ec3eeb","Work":"0e92f29b03041f13558fa567cac89dec06c4818f0a94852b1cb7e16f491e0cb2","Acceptance":"002916439c815fa240d1425218567ffca0764742556fb9460907dcd9c22458d8","Notes":"b417a2b25d01c419de17b47f02a8e5263381a92f9ecef3025c50bf20f07fab9d"}
---
# Freeze story scope and compute monotone review coverage

## Work

Guard submission by actor, completed children, ancestors and checked-out base/candidate. Persist receipts, pinned policy and reviewer instructions. Apply level, path, call, binding, size and opaque rules, supplements, host choices and carry-over.

## Acceptance

- Refuse invalid, incomplete or stale submissions without partial writes. Freeze children and scope, permit reasoned withdrawal and retain maximum rank and fixed base. Store task and role reasons.
- Levels, selectors and command IDs come from policy. No Git under lock or during replay.
- As part of this task remove only the pending tag from `test/review_selection_test.dart`, `test/review_choices_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_selection_test.dart`, `test/review_choices_test.dart` and supporting fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
