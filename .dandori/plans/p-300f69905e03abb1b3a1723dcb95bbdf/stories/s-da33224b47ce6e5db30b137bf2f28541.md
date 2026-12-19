---
format: 1
id: "s-da33224b47ce6e5db30b137bf2f28541"
kind: "story"
status: "done"
summary: "Enable reviewed stories in the default workflow"
parent: "e-654068eb178b6ad957b778776c3a963a"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:55Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:01Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T17:00:10Z","section":"Notes"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T17:06:59Z","reason":"Opus passed cutover story s-da33224b at 120468b and called PR #6 ready. Zero pending tags remain; unfiltered 3-platform CI run 50514452122 (https://github.com/sh1ny/dandori/actions/runs/50514452122) passed green; separate real-store check mise run cli -- check passed (OK: plan: 4, epic: 4, story: 19, task: 60)."}
seal: {"metadata":"270159bd7dd5193dedf5d50e5a803b19a20df47b4c5c1b63d44865b51e78a932","structure":"463b276ee5f93fe0a5d3eda4558bf10705bb4904658b851f73f0c4685becacc0","Scenario":"ece5d6cce0ba678357b3fd410a223df700b76afb50423deeaea132b44a1e0b40","Acceptance":"2aa8e8874bc9ec33c4ae584ec40dbc81837db180aa46f0c331940c0ab1c2cede","Notes":"1ff0d02c7e1cdbdf6ae85b58003e92e1cff92d2815c1ddebbb9b588ce666bbcb"}
---
# Enable reviewed stories in the default workflow

## Scenario

The final cutover activates new creation formats without migrating live work. The coordinator handles this legacy story and checks the existing store separately.

## Acceptance

- New work follows the complete path, while old work and approval history stay valid.
- Record independent review and green CI before closing this story. Later new-format stories use the shipped gate (1.4).
- Refuse cutover if any pending test tag remains anywhere in the test tree. The reviewer must confirm zero pending tests and a green unfiltered three-platform CI run before story closure.

## Notes

Separate real-store release check: `mise run cli -- check` -> `OK (plan: 4, epic: 4, story: 19, task: 60)`. Zero `@Tags(['pending'])` tags remain in `test/`; `--exclude-tags pending` retired from `tool/test_target.dart` and `test/toolchain_test.dart`. Unfiltered 3-platform CI run 50514144921 (https://github.com/sh1ny/dandori/actions/runs/50514144921) passed green at e6c7593 across ubuntu-latest, windows-latest, and macos-latest.
