---
format: 2
id: "t-31c44c91779808a17620bdfbc5297956"
kind: "task"
status: "done"
summary: "Isolate the development skill checkout"
parent: "s-99c1de18f3c03fd9d0d9b1849ef8ce81"
depends: ["t-9dfdf778b256fa141ce673285c43f59e"]
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#reader"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:33:49Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:51:07Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:54:41Z","reason":"Landed in 2e7e6ec; 3-OS CI run 50561630747 (https://github.com/sh1ny/dandori/actions/runs/50561630747) green and test/git_skill_checkout_test.dart passed locally."}
complexity: "complex"
seal: {"metadata":"63b1fa266854432ac7e371cfe72ec8c1ce9d647974ff34271f273c02464426ee","structure":"c08c49ee2a7c3eacdb2f9baf52c5b49bfd42720b372f3250a8adf57aeeee740a","Triage":"78bce847579c2803eeee41c6545ae24b8af65abcb7237b830f15c89a22a2d765","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"cbab0e6855f31e9bf5348730c30503bd2cff62887617c8e2b74e39d6380c41bd","Acceptance":"357f067e9207c4cbf5d5b6fe10a8cffa546e0ca54f65ebfaa787b5c37aad8312","Notes":"ea1c141967f23d53bd0859a3ec3a9944b63ef068957a1a720097f2bc00545ecb"}
---
# Isolate the development skill checkout

## Triage

components: yes | tool/install_dev_skills.dart:740 | Installer reuses the safe process layer.
state: yes | tool/install_dev_skills.dart:740 | Setup writes only its private checkout.
concurrency: yes | tool/install_dev_skills.dart:740 | Wait for child exit before cleanup.
boundary: yes | tool/install_dev_skills.dart:740 | Download and verify the pin.
volume: no | tool/install_dev_skills.dart:740 | One pinned checkout.
harm: yes | tool/install_dev_skills.dart:740 | A redirect could overwrite project refs.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Move tool/install_dev_skills.dart Git setup into a development-only adapter using the private launcher. Keep the injectable checkout, private fresh destination, setup-only fetch retries, detached pin verification through gitComparison and cleanup.

## Acceptance

- Reject occupied or unsafe destinations before Git. Verify exact pinned bytes in an isolated local fixture, preserving parent refs and files.
- No network or write methods become available through the shipped reader.

## Notes

Astra baseline: test/git_skill_checkout_test.dart. Activate reviewed planner input only after green bootstrap CI, in this story’s lock commit. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
