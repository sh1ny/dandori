---
format: 3
id: "s-fcdde74c8b78c6e1a17cb4dd3bebffa3"
kind: "story"
status: "open"
summary: "Submit code verdicts from installed examples"
parent: "e-9147ea5d03e0c098c022534e04932cec"
depends: []
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#reports","p-f17d7457460d555e899a04050b194a38#selection"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:33:42Z"}
seal: {"metadata":"95786847bba29445eeee12e2f6e76743ef8b4c7a7f1a54b30f6f0afe74902dbd","structure":"87065c2a4712fa5367ae496c9d511834a679658ec92842e0ed7cb6aebd6ccc9f","Scenario":"9e29eda93364c8931b199eaffeac4ed1e3f83a44fe89f3b65f91635eacbbf3a6","Acceptance":"e4c35b1fc50d046d5516017bc74cdca391a9111a57a6b17b1ea4b247d3388baa","Notes":"f85d113d52a5718cdf570534fa10d53ac42a4b8c42fa2932ee250fefc5bc15ad"}
---
# Submit code verdicts from installed examples

## Scenario

An independent reviewer can use the installed skill without reverse-engineering the wire format or mistaking a skipped suite for closure evidence.

## Acceptance

- CI runs the two separate installed JSON examples in independent fixture stores. Preserve pins, installation safety and existing verdict policy.

## Notes

Bootstrap — Enable store-based CI skips is the first story. Push breakdown alone, then push only later-story planner inputs as non-discoverable .dart.txt files under planner-inputs/ outside the shipped package. Astra commits the first story’s new test suites and current CLI lock locally only. Opus reviews the exact tests before Neon starts. Neon works here without pushing until the author upgrade is recorded and targeted tests are green. Push lock and implementation history together, never a red head. Gate all later locks on the first successful three-platform CI run with selection enabled. This publication gate is not a code dependency. For each later story copy reviewed bytes unchanged to new test paths in its own lock commit, compare Git blob IDs with planner inputs, remove staged inputs, lock against that very commit with explicit task IDs, verify manifest hashes and push both commits together. Never edit assertions to go green; take disputes to Astra and owner. No tag exclusions. Only surgical local tests; full and skill checks only on CI.
