---
format: 2
id: "t-c14acbb0dfb5116dac6372da3e2864f4"
kind: "task"
status: "done"
summary: "Classify locked paths across all parents without narrowing CI"
parent: "s-6e955a3698db440557b2f34e31a87a71"
depends: []
design: ["p-677fe677b6d6b14a3ef26401c343ea39#context","p-677fe677b6d6b14a3ef26401c343ea39#decisions","p-677fe677b6d6b14a3ef26401c343ea39#interactions","p-677fe677b6d6b14a3ef26401c343ea39#state","p-677fe677b6d6b14a3ef26401c343ea39#limits","p-677fe677b6d6b14a3ef26401c343ea39#verification","p-677fe677b6d6b14a3ef26401c343ea39#modules","p-677fe677b6d6b14a3ef26401c343ea39#evidence","p-677fe677b6d6b14a3ef26401c343ea39#review-scope"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:58:34Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:14:07Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:20:08Z","reason":"Implemented lockBaseline in comparison_scope.dart scanning all distinct parents once and routed prepareTestLockAsync and prepareTestLockUpgradeAsync through it. semantics_parents_test.dart passed locally and CI run 50623856366 passed on Windows, Ubuntu, and macOS."}
complexity: "involved"
seal: {"metadata":"436b1fc09a8bb39f8d33d716177264acf90d3b677a92996f11e978bfb1ab577c","structure":"4b1ac68079f3cbd460505994c4513514dde11afeaa782c82005fe0f11d19aa21","Triage":"b3c21989d48cc9ce7f280eb95eacc73b7b44dc1f595259abef114ef70d7df073","Design detail":"66c6a9d846bf801c04114f3cde348ffc2b37bb918294086a74269d572e09b658","Work":"d23c5fa0d9ef832e5a1c52f1adb7af4aca6f5af78925a1accd80daa5b39ea851","Acceptance":"2fc269da6c4167978306f6d6952b38d2732f8f939a78187e2b4fdffd9270cf5a","Notes":"4ed7075861e1b1a546c09ff48fd3c1bd169e5bfb34bd147b4c89d43118035b12"}
---
# Classify locked paths across all parents without narrowing CI

## Triage

components: yes | lib/src/test_lock.dart:992 | Locks govern CI
state: yes | lib/src/test_lock.dart:992 | Introduction is durable
concurrency: yes | lib/src/test_lock.dart:992 | Fence lock checkout
boundary: yes | lib/src/test_lock.dart:992 | Parent reads may fail
volume: yes | lib/src/test_lock.dart:992 | Index once per distinct parent
harm: yes | lib/src/test_lock.dart:992 | Wrong introduction suppresses tests

## Design detail

context: p-677fe677b6d6b14a3ef26401c343ea39#context
decisions: p-677fe677b6d6b14a3ef26401c343ea39#decisions
interactions: p-677fe677b6d6b14a3ef26401c343ea39#interactions
state: p-677fe677b6d6b14a3ef26401c343ea39#state
limits: p-677fe677b6d6b14a3ef26401c343ea39#limits
verification: p-677fe677b6d6b14a3ef26401c343ea39#verification

## Work

Move lock provenance selection to comparison_scope.dart. Route lock and upgrade through the same original-commit baseline. Preserve exact pinned lock, correction and verification reads. Keep ci_suites.dart:95 and test_target.dart:239 direct full-tree reads unless selecting a scope adds a rule. No workflow composition edits.

## Acceptance

- A second or later parent, case alias, directory or ancestor file prevents introduction. Distinguish root and missing parent
-  avoid parent reads for empty locks and repeated scans per file.
- CI uses the explicit complete checkout without history, detects dirty store records and preserves run, skip, retirement and no-launch fences.

## Notes

Planner suite: test/semantics_parents_test.dart. Keep existing coverage running. Do not edit the locked suite or engine.dart and store.dart; escalate a wrong test to the planner and owner.
