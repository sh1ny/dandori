---
format: 1
id: "t-3405354eff2ea555ed8b2e72bfbaf7b4"
kind: "task"
status: "done"
summary: "Validate one complete independent verdict and replay advice"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-ae07b7b7556afa7db652c736b0e986c0"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#reports","p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#candidate"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:23Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:49Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T15:15:36Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T15:28:29Z","reason":"Implemented code review verdict envelopes, findings, decisions, atomic Notes advice, and round-to-round packet baselines in 923db7f; CI run 50504639935 green on all three platforms."}
seal: {"metadata":"6d040611384ce5407beeaa332fd3959e62f9431f3939c80c44b29aeddb381727","structure":"5c22bee4350d7ed6290d071508bf42572abec259ce8370508bc8a6482c120456","Work":"a592896197c24d4089f240e88fdb6924dbf0acce481e78460f7c07fcd3ec271a","Acceptance":"2eb90640a465676c9ad4db3a892dcf73848d0078f5c8458dd3a8ea5bb5a2732e","Notes":"1d08c98126fd1e7354ca608db4cbdcffae29c7c2b30a2536b175ad827ab4394d"}
---
# Validate one complete independent verdict and replay advice

## Work

Collect strict per-role JSON once. Enforce lead, implementer and task-finisher separation, identity, scenarios, line scope, severity and decisions. Commit advice and verdict together.

## Acceptance

- Reject stale, duplicate, foreign, missing or malformed reports. Refuse unchanged first-round citations; a changed callee can block (1.2). Later unchanged major is advice, critical can block. Require each open decision even on empty changes.
- Replay preserves distinct IDs, clean roles and escaped advice. Reuse validators in registered handlers.
- As part of this task remove only the pending tag from `test/review_reports_test.dart`, `test/review_choice_verdicts_test.dart`, `test/review_packet_history_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_reports_test.dart`, `test/review_choice_verdicts_test.dart`, `test/review_packet_history_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling. Exercise later-round packet baselines, repeated reads and unchanged citations after real verdicts. Check the actor, reason, skill ID, version and digest for every report, including clean roles.
