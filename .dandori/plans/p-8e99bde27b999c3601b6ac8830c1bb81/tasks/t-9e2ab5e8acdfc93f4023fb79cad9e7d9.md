---
format: 2
id: "t-9e2ab5e8acdfc93f4023fb79cad9e7d9"
kind: "task"
status: "done"
summary: "Compile rated change proposals and pin acceptance policy"
parent: "s-0b556c8c1c5a7281969ec851832bd06a"
depends: ["t-164a99f25d8fa897d92d9c55c194919a"]
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#context","p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#interactions","p-8e99bde27b999c3601b6ac8830c1bb81#state","p-8e99bde27b999c3601b6ac8830c1bb81#limits","p-8e99bde27b999c3601b6ac8830c1bb81#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:41Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:25:59Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T19:33:04Z","reason":"Implemented rated change proposals, acceptanceMinimum/minWork/maxWork and sealed policy provenance in 26e9cfc and 8f4bad6; CI green at https://github.com/sh1ny/dandori/actions/runs/50530074048"}
complexity: "complex"
seal: {"metadata":"7a437435e81ea9d99af0cf0c3b555f962d8109283dec11374052830a641a41d4","structure":"26b24b616e1a8337c19ed2320d9bfa1b6159b001de250a06bb703d5ee4c6ee37","Triage":"a22fdb9de99556833aee01b9790fad0216d2a39d5d2f8b0aa54d65b9c0890142","Design detail":"a26239dc3548d191251c6cb1427c02eb5fa8c8f0c322c81c3121c2d6f817811c","Work":"d81062e60bfa107ce68e9ce37a757373e9aeaad44805aa4b8bbc9014596e576b","Acceptance":"108fa38d0ce5aa9555e7a7f6eb69bc0fdc9e9a0f7a227fbdc97c613f8b11b04a","Notes":"5002fc94c40c9a68c36ab3a728adf2af006109572c34ac75217498d2f37f4470"}
---
# Compile rated change proposals and pin acceptance policy

## Triage

components: yes | lib/src/workflow_loader.dart:1924 | Coordinate schema, review and triage.
state: yes | lib/src/workflow_loader.dart:1924 | Seal proposal policy.
concurrency: no | lib/src/workflow_loader.dart:1924 | No new external call.
boundary: yes | lib/src/workflow_loader.dart:1924 | Expose new workflow and packet fields.
volume: no | lib/src/workflow_loader.dart:1924 | Small fixed work lists.
harm: yes | lib/src/workflow_loader.dart:1924 | An incorrect minimum skips consent.

## Design detail

context: p-8e99bde27b999c3601b6ac8830c1bb81#context
decisions: p-8e99bde27b999c3601b6ac8830c1bb81#decisions
interactions: p-8e99bde27b999c3601b6ac8830c1bb81#interactions
state: p-8e99bde27b999c3601b6ac8830c1bb81#state
limits: p-8e99bde27b999c3601b6ac8830c1bb81#limits
verification: p-8e99bde27b999c3601b6ac8830c1bb81#verification

## Work

Declare change-v1, rated bullets, roles and bounds in default YAML. Add patchable format fields acceptanceMinimum, minWork and maxWork. Implement draft, submit, packet, request, withdraw and revise with independent findings and sealed policy provenance.

## Acceptance

- Validate distinct rated work and full or light detail on create, edit and replay. Show the maximum and reasons, including unsure. Never lower on resubmit.
- Packets expose threshold, rank and ordered patch source identities and digests. Renamed roots and patched bounds work in the native executable. Bad references and incompatible policies fail closed.
- Keep workflow vocabulary, thresholds, reviewers and skill choices in data. No default-name branches in the engine.

## Notes

Planner lock: test/planning_proposal_test.dart. Shared fixture: test/support/planning.dart. Remove only the standalone pending tag in the assigned test files when passing. Do not edit the fixture or assertions. Raise a wrong test with the planner and owner.
