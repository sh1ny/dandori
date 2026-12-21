---
format: 2
id: "t-164a99f25d8fa897d92d9c55c194919a"
kind: "task"
status: "done"
summary: "Resolve multiple roots by prefix and format"
parent: "s-0b556c8c1c5a7281969ec851832bd06a"
depends: []
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:38Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:08:15Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:25:56Z","reason":"Implemented multi-root prefix/format resolution in 0267faa; CI green at https://github.com/sh1ny/dandori/actions/runs/50528028175"}
complexity: "complex"
seal: {"metadata":"de58bd582f74dd87e8b5f057e38ceaefc2ce543abe557cef7ea9a70faa5ea271","structure":"b032d57deea1fc2e6cbdd50e1fc59b90b8526708e0783e7856a279bec81bfa70","Triage":"201327a5f25980e41868b778f321b8d1060cd91d7fd6e0b9b0935729950f71b7","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"7ddd8f2bb845a186cb3e7fb1ceffde035ca335fa82fca64566e88da6536a7bdb","Acceptance":"0999060c863e62b2ef3ee3fc1432c4bd23341bf277d9316a7ad86b8a2bec4217","Notes":"9c9a8f3f1e19259a092b0373e4b5f1a32ee3ee502c80537113f7a7e7479269e4"}
---
# Resolve multiple roots by prefix and format

## Triage

components: yes | lib/src/store.dart:475 | Loader, codec, store and discovery share root lookup.
state: yes | lib/src/store.dart:475 | Stored folder interpretation changes.
concurrency: no | lib/src/store.dart:475 | Use existing snapshot ordering.
boundary: yes | lib/src/store.dart:475 | Root lookup is public.
volume: yes | lib/src/store.dart:475 | Discovery scales with root count.
harm: yes | lib/src/store.dart:475 | Wrong prefixes hide work.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Generalize schema, public lookup, storage, graph, addresses, scoping, ordering and help for multiple root kinds. Exercise a non-software second root without review or Git.

## Acceptance

- Reject zero roots, duplicate prefixes and nested roots. Never silently pick the first. Keep singular lookup on single-root workflows.
- Native and memory clients can create, list, scope and show both roots; preserve existing paths and diagnose misplaced records.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_roots_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
