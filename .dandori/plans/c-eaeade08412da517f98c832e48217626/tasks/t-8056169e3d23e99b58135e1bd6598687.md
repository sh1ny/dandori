---
format: 3
id: "t-8056169e3d23e99b58135e1bd6598687"
kind: "task"
status: "done"
summary: "Read declared companions beside disk skills and verify setup installs only validated files, respects versions and preserves local edits across upgrades and retries."
assignee: "sh1ny"
parent: "c-eaeade08412da517f98c832e48217626"
depends: []
design: ["c-eaeade08412da517f98c832e48217626#context","c-eaeade08412da517f98c832e48217626#decisions","c-eaeade08412da517f98c832e48217626#interactions","c-eaeade08412da517f98c832e48217626#state","c-eaeade08412da517f98c832e48217626#limits","c-eaeade08412da517f98c832e48217626#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-20T10:20:38Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T10:37:39Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T10:44:34Z","reason":"Implemented disk companion collection, same-version companion digest check, and journaled recovery companion checks; CI run 50614615279 passed on Windows, Ubuntu, and macOS."}
complexity: "involved"
seal: {"metadata":"39db8b55a8a64e1c5b17e188c700650aa5ba6669c9a797a1da603a06f8bbe799","structure":"49a73902ef8d2229eae9280dd55b3ec0b9a977a3a343fb232ab41daabc2e9b02","Triage":"53bcf7dbb8543512df3f73fafc5d9a2009baa608b156242b31020d49af7f86ad","Design detail":"9b8e5e25b057a1149fcfc99c0772e0e1c4b35c25434bcbc7141ce87bca5a5ac8","Work":"6d57b278e590d30bd0884cc3ecca39134271e655c1d7b48ddbe369b8b003147e","Acceptance":"84442283e95fb8a7a0bbb1f6b61a0ba1d9aafa2bd2d17ea6a70ec7e9d0757037","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Read declared companions beside disk skills and verify setup installs only validated files, respects versions and preserves local edits across upgrades and retries.

## Triage

components: yes | lib/src/workflow_loader.dart:188 | Workflow compilation, resource resolution and setup must agree on the file set.
state: yes | lib/src/setup.dart:844 | Existing receipts record the main file and companions separately and must survive the upgrade.
concurrency: no | lib/src/setup.dart:356 | Keep the current publication order and recovery protocol; no new writer or lock.
boundary: yes | lib/src/skills.dart:183 | Supplied bytes cross from a workflow layer into agent instructions.
volume: no | tool/bundle_default_workflow.dart:30 | Only direct skill files already in the bundle or named by the workflow are needed.
harm: yes | lib/src/setup.dart:775 | Unreviewed content could steer an agent; a mistaken upgrade could overwrite a local edit.

## Design detail

context: c-eaeade08412da517f98c832e48217626#context
decisions: c-eaeade08412da517f98c832e48217626#decisions
interactions: c-eaeade08412da517f98c832e48217626#interactions
state: c-eaeade08412da517f98c832e48217626#state
limits: c-eaeade08412da517f98c832e48217626#limits
verification: c-eaeade08412da517f98c832e48217626#verification

## Work

Read declared companions beside disk skills and verify setup installs only validated files, respects versions and preserves local edits across upgrades and retries.

## Acceptance

- A single-file skill still loads unchanged. With companions, each installable name and normalized digest must match; changing only a companion fails load with the affected file and actionable repair guidance.
- Both bundled examples install with verified pins. Project and patch skills can install explicitly pinned siblings without reading unrelated files. A bad source leaves both roots untouched.
- A clean old installation upgrades and reruns with zero further writes. Same-version content changes and local edits are refused, not silently adopted. Recovery cannot certify an incomplete file set.

## Notes

None.
