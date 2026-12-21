---
format: 3
id: "t-9e86b451a17f227c435517879bb85e81"
kind: "task"
status: "done"
summary: "Resolve named cycles and step overrides from workflow data. Validate the schema and generic patches. Update the shipped workflow, generated bundle and configuration guidance."
assignee: "sh1ny"
parent: "c-1e159a639bf3432c2b1359c9e8e882e0"
depends: []
design: ["c-1e159a639bf3432c2b1359c9e8e882e0#context","c-1e159a639bf3432c2b1359c9e8e882e0#decisions","c-1e159a639bf3432c2b1359c9e8e882e0#interactions","c-1e159a639bf3432c2b1359c9e8e882e0#state","c-1e159a639bf3432c2b1359c9e8e882e0#limits","c-1e159a639bf3432c2b1359c9e8e882e0#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-21T15:15:21Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:26:27Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T16:02:07Z","reason":"Named review cycles, step overrides, patcher, shipped workflow, bundle, and docs landed in 2818671; windows-latest and ubuntu-latest passed on CI run 50835318204 (macos-latest failed runner acquisition)."}
complexity: "involved"
seal: {"metadata":"5b3cef324c87f57a67cfe215b62e667bb8dcd6c024e14dfec51b13be36c12ed4","structure":"17b6162636b0e3a1788fff847d6ecc3c0514966b29743515de09a2c2aee23139","Triage":"5a5fc2aa75705ae688e6378a6b150f930aa679bcedaa4a91c512b97e9a165e36","Design detail":"0372698b5eb9249e3fa31b2e88cc99c76eeb86ca67876f89c532bf1ce4c1b372","Work":"4ee2cc936e528575c78a136d8b7d5d2d460ad95d856a297aea8afe9712119282","Acceptance":"5f7cc49734b5ae8f636f7560b2c8b1f3c471cdb7269c00e98f1171bcde8c4d47","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Resolve named cycles and step overrides from workflow data. Validate the schema and generic patches. Update the shipped workflow, generated bundle and configuration guidance.

## Triage

components: yes | lib/src/workflow_loader.dart:2487 | Workflow compilation, live checks and replay share one effective policy.
state: yes | lib/src/integrity.dart:529 | Old submissions lack the new evidence.
concurrency: no | lib/src/engine.dart:3621 | Keep the guarded commit and configuration checks.
boundary: yes | lib/workflows/default.yaml:1 | A workflow author controls limits and release routing.
volume: no | lib/src/review.dart:1507 | Fold complete verdicts once with the existing history.
harm: yes | lib/src/code_review.dart:2473 | A wrong count can let the same implementer bypass handoff.

## Design detail

context: c-1e159a639bf3432c2b1359c9e8e882e0#context
decisions: c-1e159a639bf3432c2b1359c9e8e882e0#decisions
interactions: c-1e159a639bf3432c2b1359c9e8e882e0#interactions
state: c-1e159a639bf3432c2b1359c9e8e882e0#state
limits: c-1e159a639bf3432c2b1359c9e8e882e0#limits
verification: c-1e159a639bf3432c2b1359c9e8e882e0#verification

## Work

Resolve named cycles and step overrides from workflow data. Validate the schema and generic patches. Update the shipped workflow, generated bundle and configuration guidance.

## Acceptance

- A named editorial cycle resolves without default names. Missing limits, unknown cycle references, invalid values and overrides on unrelated steps fail to load. Step overrides win above and below cycle settings. Existing step patches still work.
- Both shipped cycles allow three verdicts. Changing either leaves the other unchanged. A quick change pins each separately. Reloading higher or lower settings does not change pins. Legacy fallback comes from workflow data.
- Withdrawals and invalid reports spend nothing. A request followed by a pass uses two rounds. Revising the last pass or receiving the last request cannot buy a further submission. An unpinned four-verdict history still passes check but a new submit fails without a write.
- A single code verdict across several roles consumes one round. The final pass permits finish. Further fixes require owner reassignment to a different implementer, preserving blockers and lifetime count. Replay rejects forged limits and counters.

## Notes

None.
