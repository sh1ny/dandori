---
format: 2
id: "t-1c64e3e7ea6eb670d45500eb6712d3eb"
kind: "task"
status: "done"
summary: "Declare cycle inputs on consuming registrations and review policy validation. Leave comparison, lock and review policy moves to B and C."
parent: "s-d8f6dccc23d1f6803f118559443b16d6"
depends: ["t-558d473cf69f293a34f81c3a3110c6b5"]
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#verification","p-fc48af457dd80ae8e80a065fa42f4231#recheck"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:37Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T01:21:23Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T16:09:31Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T16:14:28Z","reason":"The shipped checks reviewVerdict, codeReviewSubmit, codeReviewVerdict and codeReviewRelease and any step with a review policy require cycles where used. seam_module_policy 6/6 and seam_module_inputs 16/16 pass locally."}
complexity: "complex"
seal: {"metadata":"d314c773b258cc9e6bbd9eb32cd87a384fc94e5d65a07cae1636e7d12c95c9c9","structure":"aa6af398ecadb533789bb141d6b96df64f363217e5571bd62512ba0f46432929","Triage":"7e90ca6dd380ebdf006c5d0036eef95a6dfb9e88667fa66920f30bc207b0c359","Design detail":"393a0b82616c3970b021cc576e3e28c46b3ccf92a344b12efd7dfe228ea8d80a","Work":"6fc3ae6d194e4f8d334c06154f774a6eb935503e30bec335ab96caae5d19779e","Acceptance":"c6818976de9ca2a947a6e66304b6c4807a58d92589f427ad255a30b88bcd8922","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind the shipped cycle consumers without coupling unrelated uses

## Triage

components: yes | lib/src/modules/default/shipped_modules.dart:315 | Keep default-only questions and cycles-only custom steps valid. Preserve the existing review and release checks.
state: yes | lib/src/modules/default/shipped_modules.dart:315 | Keep default history, digests, lock behavior and JSON unchanged in either module order.
concurrency: no | lib/src/modules/default/shipped_modules.dart:315 | Read one immutable configuration per operation.
boundary: yes | lib/src/modules/default/shipped_modules.dart:315 | A missing cycle owner must fail before any provider or command starts.
volume: yes | lib/src/modules/default/shipped_modules.dart:315 | Do not add repeated validation, providers or graph walks.
harm: yes | lib/src/modules/default/shipped_modules.dart:315 | Fail a bound cycle consumer or review policy without its owner. Unrelated default registrations must still load and run.

## Design detail

context: A missing cycle owner must fail before any provider or command starts.
decisions: Require cycles for reviewVerdict, codeReviewVerdict and cycle-dependent policy only where used.
interactions: Keep default-only questions and cycles-only custom steps valid. Preserve the existing review and release checks.
state: Keep default history, digests, lock behavior and JSON unchanged in either module order.
limits: Do not add repeated validation, providers or graph walks.
verification: Run test/seam_module_policy_test.dart and the relevant existing seam suites.

## Work

Declare cycle inputs on consuming registrations and review policy validation. Leave comparison, lock and review policy moves to B and C.

## Acceptance

- Fail a bound cycle consumer or review policy without its owner. Unrelated default registrations must still load and run.
- Keep default and cycles independently usable, preserve omitted and reversed selection, named_cycles and seam_review_fixes.

## Notes

None.
