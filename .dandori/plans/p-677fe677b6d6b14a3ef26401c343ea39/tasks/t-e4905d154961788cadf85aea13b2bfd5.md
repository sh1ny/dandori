---
format: 2
id: "t-e4905d154961788cadf85aea13b2bfd5"
kind: "task"
status: "done"
summary: "Pin cumulative and round comparisons for submit and packet"
parent: "s-92820329d410f94a36917369a87829fe"
depends: []
design: ["p-677fe677b6d6b14a3ef26401c343ea39#context","p-677fe677b6d6b14a3ef26401c343ea39#decisions","p-677fe677b6d6b14a3ef26401c343ea39#interactions","p-677fe677b6d6b14a3ef26401c343ea39#state","p-677fe677b6d6b14a3ef26401c343ea39#limits","p-677fe677b6d6b14a3ef26401c343ea39#verification","p-677fe677b6d6b14a3ef26401c343ea39#modules","p-677fe677b6d6b14a3ef26401c343ea39#review-scope"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:58:29Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T11:17:35Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T11:29:08Z","reason":"Moved TreeComparisonResult, diffTextLines, tree filters, and digests into comparison_scope.dart; routed submit and packet through compareSubmission and comparePinnedRound. semantics_bases_test.dart passed locally and CI run 50618923388 passed on Windows, Ubuntu, and macOS."}
complexity: "complex"
seal: {"metadata":"ca514d6123bcb8a6794d70e97f1b55e0f986bec798c3c03b568e057d68fd21aa","structure":"faf74c4d9dccb974be457cfdb005e0453c4166bc998729b546a4886296a4c5bf","Triage":"25e7c29751a90fbda9d993feb1f9e48dcbb349c775311fd6ab0389224963cfc6","Design detail":"66c6a9d846bf801c04114f3cde348ffc2b37bb918294086a74269d572e09b658","Work":"cf8c4dd3ec94b32f40d6b2e7e520dcea4ab67ed98db9a0b9df34acce05e41457","Acceptance":"45f41b0a5e9608542590ada8f53308fae1dc0e377f84b14abed4be47493813ef","Notes":"be8b468d147b7d6acfd890d5e03378872306684433ca5245a8fb2266f552c0da"}
---
# Pin cumulative and round comparisons for submit and packet

## Triage

components: yes | lib/src/code_review.dart:1057 | Packet reconstructs submission facts
state: yes | lib/src/code_review.dart:1057 | Last verdict survives withdrawals
concurrency: yes | lib/src/code_review.dart:1057 | HEAD can move
boundary: yes | lib/src/code_review.dart:1057 | Git blobs and sealed digests must match
volume: yes | lib/src/code_review.dart:1057 | Avoid repeating identical diffs
harm: yes | lib/src/code_review.dart:1057 | A stale base shows the wrong code

## Design detail

context: p-677fe677b6d6b14a3ef26401c343ea39#context
decisions: p-677fe677b6d6b14a3ef26401c343ea39#decisions
interactions: p-677fe677b6d6b14a3ef26401c343ea39#interactions
state: p-677fe677b6d6b14a3ef26401c343ea39#state
limits: p-677fe677b6d6b14a3ef26401c343ea39#limits
verification: p-677fe677b6d6b14a3ef26401c343ea39#verification

## Work

Move review tree filters, digests and comparison selection into comparison_scope.dart above ComparisonSource. Route submit and packet through it. Keep thresholds, hit merging and role selection in review. Reuse an equal comparison and preserve read order and diagnostics.

## Acceptance

- Require stable exact HEAD and cumulative ancestry. Keep the first base and last reviewed candidate across attempts without requiring successive ancestry.
- Preserve exclusions, modes, EOF and opaque changes, digests, pinned signals, size exclusions and roster. Roster needs no Git. Role packets use pinned round objects, legacy fallbacks and reject mismatched or unavailable evidence.

## Notes

Planner suite: test/semantics_bases_test.dart. Keep existing coverage running. Do not edit the locked suite or engine.dart and store.dart; escalate a wrong test to the planner and owner.
