---
format: 2
id: "t-18e8db2c22422a0539de67f694858ec5"
kind: "task"
status: "done"
summary: "Select waiting prerequisites and close the remaining lock imports"
parent: "s-698181072017bef3c15071d999a91f0c"
depends: ["t-7875a6a0d4bc4c600ca4158fb87055af"]
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#graph","p-b231681eeca32feb60a5f7092b291df2#split","p-b231681eeca32feb60a5f7092b291df2#changes"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:19:12Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T01:36:18Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T01:44:09Z","reason":"The waiting parent list asks the bound checks for a priority, and no engine file imports the lock or comparison rules. seam_lock_guidance (25), seam_lock_cases (8), seam_lock_graph (19), seam_lock_format (55), seam_lock_proof (17) and the import, guidance, output and planning suites pass here. CI run 51484015967 passed on Windows and Linux; macOS was still waiting for a runner."}
complexity: "complex"
seal: {"metadata":"e4c6d652bd74b343f676d4ea230047aee9ef88a79100140a21809273f2d2720c","structure":"fa7d30490f37a10f25296c8824c4edc517ec0629254cc97dc8fa86799b761295","Triage":"69cea933bc5a16c3e4975928e4b01753ec10c4f909866f1dba9b2e6b5ca4923a","Design detail":"83a58c1eb271b0b2eb99102ba85c2aa462d37764801ca51e796d25c568be346e","Work":"468d1781c5a5d64b37fd6f836fb7ce2580aba37a1a4151d4efdc387ae59c3d45","Acceptance":"1068b18ddab94205734be7f131f789ef3d3e2dd63306b332e2b2e25eade35113","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Select waiting prerequisites and close the remaining lock imports

## Triage

components: yes | lib/src/discovery.dart:1793 | Waiting selection and projection share one decision rule.
state: yes | lib/src/test_lock.dart:144 | Advice reads sealed state, not the checkout.
concurrency: yes | lib/src/engine.dart:4790 | Use the graph after a write for hints.
boundary: yes | lib/src/prime.dart:233 | Preserve actor and option values.
volume: yes | lib/src/graph_eval.dart:838 | Do not add scans or change guard counts.
harm: yes | lib/src/discovery.dart:1871 | A suggested prerequisite is not authorization.

## Design detail

context: The last direct import selects a lock before child completion.
decisions: Use the internal priority function in declared order.
interactions: Reuse the read evaluator and existing waiting description.
state: Both selectors see one folded state.
limits: Leave ready next and the description contract unchanged.
verification: Run seam_lock_guidance and the import, module view, guidance and output suites.

## Work

Add the waiting decision to the same bound registration and remove the final discovery import. Prove the graph and discovery changes together against the before captures. Do not implement the exact C guard.

## Acceptance

- Preserve eligibility, source and blocked behavior, empty, live and closed child cases, ordinary completion fallback, loops and post-write hints. A different guard with the same spelling gets no priority.
- Compare show, next with and without person, prime, session and parent hints with actual actions for every lock state. Preserve token values, option order, roles, warnings, omissions, blocked actions and conditional routes. No display preparation or extra provider calls.
- Two reached priority calls per displayed waiting parent, one target snapshot in source and none outside, two activation guard calls on ready next. Keep no-ready refusal counts with person filtering.
- No core import reaches lock or comparison policy, and no lock vocabulary leaks through the public module type graph. Keep existing import and callback guards intact.

## Notes

None.
