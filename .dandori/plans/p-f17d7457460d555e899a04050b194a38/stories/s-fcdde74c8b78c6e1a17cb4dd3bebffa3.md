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
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T00:31:49Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"fed7700e78fa5b2530752ff08668b0d7bb4bfe50","red":"Static red evidence (skill tests CI-only, not run locally): b056a3f ships only SKILL.md for dandori-code-review. Neither pass-code.json nor request-code.json exists for the installed-example fixture to load. Reviewed inputs at 570eda62f22f6a0fb3ea08f81a3b7682a4efa6d6: planner-inputs/review_examples_test.dart.txt blob b33850eb5e97672f048c9525916743793c979547 -> test/review_examples_test.dart","files":[{"path":"test/review_examples_test.dart","mode":"100644","blob":"b33850eb5e97672f048c9525916743793c979547","bytes":2213,"sha256":"6f494c23071e93b534976fdc0bd70fcd684b6e332274480812d8d6a42a669bc2","task":"t-53ee10c8718aa302cd08a4926720602c","introduced":true}],"manifestDigest":"0b8b3b305898a5c89d36500864fc62fad0675fb78efd71ba924b15cdd279acf6"}}
seal: {"metadata":"af1b413e581c33f8792c627eda386cf50d72a62e68fa321d990b1785e8f78041","structure":"87065c2a4712fa5367ae496c9d511834a679658ec92842e0ed7cb6aebd6ccc9f","Scenario":"9e29eda93364c8931b199eaffeac4ed1e3f83a44fe89f3b65f91635eacbbf3a6","Acceptance":"e4c35b1fc50d046d5516017bc74cdca391a9111a57a6b17b1ea4b247d3388baa","Notes":"f85d113d52a5718cdf570534fa10d53ac42a4b8c42fa2932ee250fefc5bc15ad"}
---
# Submit code verdicts from installed examples

## Scenario

An independent reviewer can use the installed skill without reverse-engineering the wire format or mistaking a skipped suite for closure evidence.

## Acceptance

- CI runs the two separate installed JSON examples in independent fixture stores. Preserve pins, installation safety and existing verdict policy.

## Notes

Bootstrap — Enable store-based CI skips is the first story. Push breakdown alone, then push only later-story planner inputs as non-discoverable .dart.txt files under planner-inputs/ outside the shipped package. Astra commits the first story’s new test suites and current CLI lock locally only. Opus reviews the exact tests before Neon starts. Neon works here without pushing until the author upgrade is recorded and targeted tests are green. Push lock and implementation history together, never a red head. Gate all later locks on the first successful three-platform CI run with selection enabled. This publication gate is not a code dependency. For each later story copy reviewed bytes unchanged to new test paths in its own lock commit, compare Git blob IDs with planner inputs, remove staged inputs, lock against that very commit with explicit task IDs, verify manifest hashes and push both commits together. Never edit assertions to go green; take disputes to Astra and owner. No tag exclusions. Only surgical local tests; full and skill checks only on CI.
