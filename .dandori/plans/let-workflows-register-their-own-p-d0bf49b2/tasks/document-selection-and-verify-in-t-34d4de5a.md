---
format: 2
id: "t-34d4de5a58d54be20403a2ff27b9b1e0"
kind: "task"
status: "done"
summary: "Document selection and verify integrated parity"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-d6b8e1fd2a4f2f0bdafb39947c472f48","t-990d2dbed89c4c89635f2038cd38029f"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:52Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:54:13Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:05Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:06:06Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:39:13Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:41:32Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:06:05Z","section":"Notes"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:57:18Z"}
  - {"action":"edit","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T12:11:42Z","section":"Notes"}
  - {"action":"edit","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T12:29:47Z","section":"Notes"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T12:39:01Z","reason":"Documented module trust boundary, explicit selection, omitted v1 vs empty list, load-time/run-time diagnostics, moved model members, and public desk example in docs/workflow-reference.md (b210970, 77b1ddb). Verified all 8 WorkflowModule registration types implemented (refusal case empty), all 6 scopes compiled/patch-validated through one mechanism, single GraphSnapshot frozen view build count, zero core branches on module id, t-f08d348d resource guard and t-7a910d58 verdict fold complete. Replay comparisons at b210970a4b473285305a13037878d9219fee696f (store sha256 684187e593e666ccdf013c0fb039d0adba11e6721b4389c50c943785b980a671) against 6915c8f0 and a5f2bab3: 220 records, 1014 prefixes, 0 diffs, exit 0. 3-OS CI green at b210970 (run 51054944972) and 77b1ddb (run 51058279475)."}
complexity: "involved"
seal: {"metadata":"5d25b2172b76b12abc53f681ac1eeaf48cd417a6ccdc3fb619c2120d223b8703","structure":"96f55d751d0a41851eb9c0f96ef4011137539f63fba0a3d7350171972996ec2a","Triage":"f7130f07d3dc4fcd54f729b6c9b301f0ff22091ba34e30200cbe0fb0c75fac6a","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"65a93c3cc32c272004ff9160800e309e16f3b7c50527ef258a56efd3ba133f35","Acceptance":"82cd4166dcdef19058ce20649d88fdd3c9ee3cdc25610d525d91d1b23f22b160","Notes":"02748ea9edd7f909411bd70cb1a3ee29efd033564cc4298fab894df406827d1e"}
---
# Document selection and verify integrated parity

## Triage

components: yes | lib/src/configuration.dart:290 | Explain trusted installation, legacy omission, explicit selection and diagnostics. Exercise the public editorial example and run the frozen comparison on the final candidate.
state: yes | lib/src/configuration.dart:290 | Reuse the selected graph without changing it.
concurrency: yes | lib/src/configuration.dart:290 | Interleaved callers must not share mutable configuration.
boundary: yes | lib/src/configuration.dart:290 | The public fixture works without internal imports. Capture the integrated and candidate SHAs and zero differences. Run check and report the three-platform CI results.
volume: yes | lib/src/configuration.dart:290 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/configuration.dart:290 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Explain trusted installation, legacy omission, explicit selection and diagnostics. Exercise the public editorial example and run the frozen comparison on the final candidate.

## Acceptance

- The public fixture works without internal imports. Capture the integrated and candidate SHAs and zero differences. Run check and report the three-platform CI results.
- Complete t-f08d348d1ebdae6c67ac38fdafe73b0b and t-7a910d582707fc4346cbd0b34d8a2710 before integrated verification. Include the resource guard and verdict fold results in the handoff.
- PR gate: Core has no branch on module id. The default workflow's checks, read steps and shapes live in the shipped module and merge like any other module; no private default tables remain in core.
- PR gate: By merge, implement every registration type used by a selected module or refuse it at load, naming the module and unsupported registration. No registration may load silently unused.
- The frozen graph view is built once per GraphSnapshot and reused by every module check and read step; a test counts builds (no timing limits).
- PR #19 does not merge until all six scopes (workflow, kind, format, section, step and transition) are declared, compiled and patch-validated through one mechanism.
- Document the in-process trust boundary, installed IDs, explicit selection for new workflows, omitted v1 versus empty lists, diagnostic paths and a minimal public example in docs/workflow-reference.md. Stock CLI users cannot install code through YAML. Explain that external plugins still run out of process.
- Verify the public editorial workflow with no shipped module, a required desk, typed shape, mismatched live and replay checks, editor role, ready child and waiting parent. Assert event order, no write on failure, command identity, diagnostic type, rule and path, unchanged bytes and no extra provider calls. Also exercise explicit empty and omitted legacy selection without review.
- Compare deterministic before-change JSON from the merged baseline with the candidate: paths, order, choices, omissions and values, including waiting and session views. Preserve shipped output; only remove unearned review guidance and correct non-review labels. Use self-contained fixtures, in-memory stores and event barriers, never source, prose or elapsed-time assertions.
- Check RR-N1 through RR-N4 and retain the locked replay budget of 21. Run named_cycles, cycle_verdict and cycle_handoff alongside existing replay and code-review fixtures. Do not revive retired suites. Reconcile shipped declarations and regenerate the bundle only if needed.
- Preserve the readable-store table, JSON, workflow-derived index columns, index exclusion and legacy layout fixtures. Do not change guarded repair, path allocation, checkout checks or pending releases. Do not expand any deferred audit exception.
- Check bundle churn and migration separately against the part I estimates. Stop for the owner at 50% growth or any plan limit. Format before locking and require planner review and owner grants for protected corrections. Run targeted files locally and the full Windows, macOS and Linux suites only in CI.
- PR gate (review 6451280379): synchronous, asynchronous and setup compilation must each reject unsupported selected registrations at load before any provider starts. A selected section validator must run on its bound paths or be refused if unsupported.

## Notes

From 438d545 PR review: docs/workflow-reference.md:57 must document actorRole for readCommands[], including the modules.missing_actor_role refusal and that the role must be listed in roles.

Owner size decision (item 607, 2026-12-22): finish part I as one change. Measured 955 KB in total at ae66765 (code and docs 396 KB, tests 253 KB, records 306 KB) against the 350 KB estimate. The 525 KB stop point was passed during Story 1's fixes and was reported only now.

Final replay comparisons at candidate b210970a4b473285305a13037878d9219fee696f (frozen store from git archive b210970a4b473285305a13037878d9219fee696f .dandori, sha256 684187e593e666ccdf013c0fb039d0adba11e6721b4389c50c943785b980a671):
- Baseline 6915c8f0abfa7da5d10947be22a45687ea367884 vs b210970a4b473285305a13037878d9219fee696f: 220 records, 1014 prefixes, 0 diffs, exit 0.
- Baseline a5f2bab38f873d0031cc4e2d67294e50e106622f vs b210970a4b473285305a13037878d9219fee696f: 220 records, 1014 prefixes, 0 diffs, exit 0.
