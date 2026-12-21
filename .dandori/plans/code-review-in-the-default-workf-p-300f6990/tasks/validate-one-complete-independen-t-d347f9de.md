---
format: 1
id: "t-d347f9de487843a8777f6ce8728b8359"
kind: "task"
status: "dropped"
summary: "Validate one complete independent verdict and replay advice"
parent: "s-f21521a642bb249a581dad27a7bfc040"
depends: ["t-610dd1ee0b280384344e41bac27c8b1b"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#reports","p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#candidate"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:26Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T12:40:49Z","reason":"Owner chose on Orca item 554 to drop and recreate this task so its dependencies match what its tests need (breakdown review round 1); Ormy records it for the owner."}
seal: {"metadata":"b29616ea87c62936b1a0b3e85c1990ce1fc4fa361a1d6321e49fd47d36bd12c3","structure":"5c22bee4350d7ed6290d071508bf42572abec259ce8370508bc8a6482c120456","Work":"a592896197c24d4089f240e88fdb6924dbf0acce481e78460f7c07fcd3ec271a","Acceptance":"fbe0e83091bf2c7523849243853eb72b53069ba4bbdd35369d8617e778b71624","Notes":"03bc22fa9f0a5936a627d9079b73ade0ba111f7eed08358c7ac1a36b5669d225"}
---
# Validate one complete independent verdict and replay advice

## Work

Collect strict per-role JSON once. Enforce lead, implementer and task-finisher separation, identity, scenarios, line scope, severity and decisions. Commit advice and verdict together.

## Acceptance

- Reject stale, duplicate, foreign, missing or malformed reports. Refuse unchanged first-round citations; a changed callee can block (1.2). Later unchanged major is advice, critical can block. Require each open decision even on empty changes.
- Replay preserves distinct IDs, clean roles and escaped advice. Reuse validators in registered handlers.

## Notes

Astra locks `test/review_reports_test.dart`, `test/review_packets_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
