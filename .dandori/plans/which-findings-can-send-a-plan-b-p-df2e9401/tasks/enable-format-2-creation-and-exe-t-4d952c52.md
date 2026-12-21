---
format: 1
id: "t-4d952c5265fff94445fab25733fe8c57"
kind: "task"
status: "done"
summary: "Enable format 2 creation and exercise the installed CLI."
parent: "s-8c821caddd37111b3284654bb26e6c11"
depends: ["t-75671f1987dcd63a67dfded9ebcd828c"]
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#rounds","p-df2e940137f2e6eb769d669433a77e72#risk","p-df2e940137f2e6eb769d669433a77e72#advice","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:33Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:53Z","section":"Notes"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:22:12Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:23:20Z","reason":"Enabled createFormat: 2 for default plans while keeping work items at format 1; test/review_creation_test.dart (2 tests), test/draft_test.dart (5 tests), and test/cli_test.dart (4 tests) pass."}
seal: {"metadata":"e5438303b60b5018cd5dbc253e29f4397bdc1bed2e933e843a68000fad1d5521","structure":"939c801fee12541fca6ccf3e7a20e853bb8cfc20a7fdad344e3db17b479df5cc","Work":"151c101d87d80343982d6fbf106b8e52e9a0cf586480ff6ecc24fbc57340049c","Acceptance":"9ed10230024adf5a48a675014834710df5f29fca2779c336ba2f14dfc608b3ce","Notes":"e356e6ca7a4ef8da949338e3c07bae27d7be4f6c723f9a95781478454393c864"}
---
# Enable format 2 creation and exercise the installed CLI

## Work

Switch default plan creation to format 2 only after review works end to end. Preserve format 1 work items and test the installed command with real pipes, files and locking.

## Acceptance

- The default workflow rejects new plans without Risk and creates valid format 2 plans. A newly accepted plan can own format 1 work.
- Real file and stdin reports survive a restart and preserve literal text. A held project lock refuses the write without changing the plan.

## Notes

Astra owns the locked tests in `test/review_creation_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.

The owner approved migrating the creation cases in `test/draft_test.dart` and `test/cli_test.dart` on 2026-12-18 in Orca item 535. These tests remain locked.
