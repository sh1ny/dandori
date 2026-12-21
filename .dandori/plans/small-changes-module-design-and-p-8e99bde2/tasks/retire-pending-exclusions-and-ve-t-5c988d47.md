---
format: 2
id: "t-5c988d47c2a483328acf9ea75d922a35"
kind: "task"
status: "dropped"
summary: "Retire pending exclusions and verify both creation paths"
parent: "s-b9882a374b45ef70d75e9c6be782c3bf"
depends: ["t-1aab029b974798aee618e5d8fda0a1a8"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification","p-8e99bde27b999c3601b6ac8830c1bb81#modules"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:57Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T18:16:18Z","reason":"Recreated by the planner with corrected dependencies after Opus breakdown review round 1 (skills now depend on the review task; cutover joins skills and raise). Dropped by Ormy for the owner."}
complexity: "complex"
seal: {"metadata":"eb1ca4e4c102658835cc311b02709673a01e7603879f725c6abe17dedbbbbc1e","structure":"b20872e70434985389b81d6e69a90487e155c8337743edeadaba4cc5cbd64510","Triage":"b3262931bff5458149187e05edefc8c4a5d5840af671c0de8658fe1d41d2b820","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"091cc139ac7df942600967e0634987c416d67e549e650cf2365995a271b53986","Acceptance":"cecd4220c5861c4e45d42fd7fcba60afb12193ad93f8cf8f2da09032bd0b74fc","Notes":"7081ee40fd6075e4815353de9dcdb6ed1f7308973ec21dc6e0ceca186b580237"}
---
# Retire pending exclusions and verify both creation paths

## Triage

components: yes | tool/test_target.dart | Native and package creation agree with CI.
state: no | tool/test_target.dart | No new history fields.
concurrency: no | tool/test_target.dart | CI waits for command completion.
boundary: yes | tool/test_target.dart | The CI selector changes.
volume: no | tool/test_target.dart | No extra suite passes.
harm: no | tool/test_target.dart | No new write authority.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Remove the last assigned marker and CI exclusion together. Restore the unfiltered testArguments assertion in toolchain_test. Check zero pending tags in the test tree manually and record the real-store check separately. Do not read source or records from tests.

## Acceptance

- Native and package clients create default change and locked story formats alongside old records. Verify an independent workflow still runs.
- No pending tags or exclusions remain. Require unfiltered CI evidence on Windows, macOS and Linux and record the release check in story Notes.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_cutover_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
