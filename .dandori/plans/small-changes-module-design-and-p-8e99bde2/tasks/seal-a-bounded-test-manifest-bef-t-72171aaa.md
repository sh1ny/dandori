---
format: 2
id: "t-72171aaa34b705cf1dde8f15e38ce067"
kind: "task"
status: "done"
summary: "Seal a bounded test manifest before activation"
parent: "s-0712ae466c2e3c12678bc0dd6036ab8a"
depends: []
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:24Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T18:27:27Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T18:41:49Z","reason":"Implemented testLock policy, story-v3 lock-tests, offline replay and readiness checks in 556ee02; CI green at https://github.com/sh1ny/dandori/actions/runs/50524723629"}
complexity: "complex"
seal: {"metadata":"dc55510636a9865de1faa112cbd6d94bc51cc035b66625c7812ff4090d16baff","structure":"99101a46cd8fd38e9a28a1a7cec085f251d92d639c04f845f04afeeae05db45b","Triage":"6087697b26a5837aadf24f693877756eb325fb399ee884c086afa4bb0a25f075","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"3ddd03f23fbb92661b497c47082abed84d209d7f4acdf3bf47fec0418876c729","Acceptance":"e1f152da494ae37139ee2d4c819cda6b1adb441fe417be3b0f28a69a853a90dd","Notes":"3e81925f57711857929436237866de2d1deaa9e0bbb695ff590191cc3bb5be28"}
---
# Seal a bounded test manifest before activation

## Triage

components: yes | lib/src/workflow_loader.dart | Compiler, engine and Git reader share a file policy.
state: yes | lib/src/workflow_loader.dart | Persist manifest and lock event.
concurrency: yes | lib/src/workflow_loader.dart | Recheck store after Git reads.
boundary: yes | lib/src/workflow_loader.dart | New JSON evidence and format.
volume: yes | lib/src/workflow_loader.dart | Bound blob reads and path lists.
harm: yes | lib/src/workflow_loader.dart | Invalid paths could read unrelated data.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Add the optional file policy to schema 1, loader, model, patches, guards, help and offline replay. Add story-v3 with existing review behavior, initially selected by patch. Implement author lock-tests and task readiness through one snapshot decision. Use raw ComparisonSource blobs outside the lock.

## Acceptance

- Patch kinds[id=story].createFormat to 3. Refuse starts before lock, including block and resume. Allow explicit justified empty sets and later story tasks, not another lock.
- Validate files, evidence, HEAD, paths, modes, limits and marker positions. Store protected raw and permitted-deletion digests. Preview, drift or stale snapshots cannot commit. Show lock guidance and replay without Git.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_manifest_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
