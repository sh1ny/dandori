---
format: 2
id: "t-7875a6a0d4bc4c600ca4158fb87055af"
kind: "task"
status: "done"
summary: "Validate all sealed claims once per bound graph check"
parent: "s-698181072017bef3c15071d999a91f0c"
depends: ["t-66a1042c345d993fa690782b12ca11c2"]
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#graph","p-b231681eeca32feb60a5f7092b291df2#comparison","p-b231681eeca32feb60a5f7092b291df2#split"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:19:10Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T01:29:33Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T01:36:14Z","reason":"The graph runs each bound whole-graph check once, and graph.dart no longer imports the lock rules. seam_lock_graph (19), seam_lock_cases (6), seam_lock_format (55), seam_lock_proof (17) and the neighbouring lock suites pass here. CI run 51483106614 passed on Windows and Linux; macOS was still waiting for a runner."}
complexity: "complex"
seal: {"metadata":"5773c929217384de29d980e4e672ce3d4a3bb4a68c51c2b40e001a826bcef92c","structure":"2f7ba2d116511498e38787a6fdda7d43b191f0edce9e18f93bd2150463ad7b93","Triage":"f52ba385ffe74ed84e8ea9bc56719964b26eb837095444d025e3bba420d9d95a","Design detail":"46dd9fd826e9025e6dba9b3c9a8d62d0dee27ea2296dc0dd002a01c2f0553d36","Work":"59230b3bb9827b820782aaf23269a46b7f8e9df09e8945152942a5cbad68671f","Acceptance":"ca9abd9e15ba0744ece6bfe69fe27645a75af0bfe931c00b5823fc24c7fe2ee5","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Validate all sealed claims once per bound graph check

## Triage

components: yes | lib/src/core/checks.dart:245 | The registry supplies validation to the graph.
state: yes | lib/src/graph.dart:654 | Later statuses must retain claims.
concurrency: no | lib/src/graph.dart:635 | Use one provisional snapshot.
boundary: yes | lib/src/test_lock.dart:160 | Ownership requires actual direct children.
volume: yes | lib/src/test_lock.dart:3099 | A full scan per record repeats work.
harm: yes | lib/src/test_lock.dart:213 | One conflicting claim defeats retirement.

## Design detail

context: Status invariants miss old locks.
decisions: Use the internal manifest check for whole-graph diagnostics.
interactions: Resolve bindings across effective transitions before the sorted status pass.
state: Keep all claims, including those outside the selected subtree.
limits: Collect once per validation and skip unbound registrations.
verification: Run seam_lock_graph and the existing ownership and CI fixtures.

## Work

Only after the first story finishes, attach graph validation to the shipped manifest registration. Replace the direct graph call at pass six. Leave the two status checks where they are.

## Acceptance

- Run each bound graph function once in first binding order before status checks across all formats. No bound guard means no claim walk. Selection alone and reclaimed names do not count.
- Keep one all-unit collection, sorted diagnostics, effective upgrade associations, direct leaf checks and retirement proof rules. Reject conflicts after the source status and across closed units. No per-item rebuild.
- Keep live and offline behavior for the D2 suffix, D3 task key, missing provenance, helpers, aliases and introduced dropped suites. Do not expose replay state on a public callback.

## Notes

None.
