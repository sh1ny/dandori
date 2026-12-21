---
format: 2
id: "t-760e0803b5a3b58ff2bff945a6a78080"
kind: "task"
status: "done"
summary: "Legacy absence warns. Stale and missing readable indexes fail check. Reindex repairs only owned output and never alters records."
parent: "s-11cf5a0be2baceadb83a9fffbf561472"
depends: ["t-780972bdce63eb005fe35fb3550a4cb4"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#index","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:56Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:52:45Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:52:48Z","reason":"Implemented guarded index ownership checks, auto-refresh, check freshness and reindex maintenance; test/readable_refresh_test.dart and test/readable_index_faults_test.dart pass."}
complexity: "complex"
seal: {"metadata":"b4d063a5eeb329eee1d9c496855b09cbf69bf7ce92f7b675c1b6716400512d33","structure":"6eaa4b3cb0dc11f777964a8ff04144558a56949fcb3b666ecebd19718dcc47ee","Triage":"ab8d49279831d209fcffa6592644fb3d059c187c9a019a04c62136f55dd05319","Design detail":"0dba0cd9e3a19d755efed839e1550a9166d93adb2529868adaed198d9b1b7645","Work":"0f7884c7211ec11b6025ad5010333ac449e2b43ba292997864433b06ec1cdc73","Acceptance":"68179cf9c5975b7e8f5b088c5da571ac5c5e3478699e29746834fcdc92464d47","Notes":"5399048280d03db14bfef2227d09a5f2f752382e635511f50c4de49f76702f95"}
---
# Refresh and check the index under the guard

## Triage

components: yes | lib/src/guarded_commit.dart:997 | Coordinate lib/src/guarded_commit.dart with the project snapshot.
state: yes | lib/src/guarded_commit.dart:997 | A write can overwrite a user file or return false success.
concurrency: yes | lib/src/guarded_commit.dart:997 | Use the locked view or recheck after release.
boundary: yes | lib/src/guarded_commit.dart:997 | Legacy absence warns. Stale and missing readable indexes fail check. Reindex repairs only owned output and never alters records.
volume: yes | lib/src/guarded_commit.dart:997 | Bound work by inventory size and ID length.
harm: yes | lib/src/guarded_commit.dart:997 | A write can overwrite a user file or return false success.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Add reindex, check freshness and once-per-dirty-interval atomic publication including repair and committed prefixes. Refuse unmarked INDEX.md before mutation. Distinguish stale, occupied, unsafe and uncertain results. Cover merge conflict regeneration.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Compare bytes before and after writes, previews, stale checks, collisions and repair.

## Work

Add reindex, check freshness and once-per-dirty-interval atomic publication including repair and committed prefixes. Refuse unmarked INDEX.md before mutation. Distinguish stale, occupied, unsafe and uncertain results. Cover merge conflict regeneration.

## Acceptance

- Legacy absence warns. Stale and missing readable indexes fail check. Reindex repairs only owned output and never alters records.
- Compare bytes before and after writes, previews, stale checks, collisions and repair.

## Notes

Baseline: test/readable_refresh_test.dart. Follow the module boundaries and workflow independence in the accepted design.
