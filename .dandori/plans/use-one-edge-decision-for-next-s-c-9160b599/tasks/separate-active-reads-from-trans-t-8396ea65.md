---
format: 3
id: "t-8396ea6523258dccd92917d8a8f41f97"
kind: "task"
status: "done"
summary: "Separate active reads from transition checks in both shipped descriptions. Share plain field rendering without changing waiting output. Count calls and check existing output cases."
assignee: "sh1ny"
parent: "c-9160b59944e94fc5e9c14c30ccc87308"
depends: []
design: ["c-9160b59944e94fc5e9c14c30ccc87308#context","c-9160b59944e94fc5e9c14c30ccc87308#decisions","c-9160b59944e94fc5e9c14c30ccc87308#interactions","c-9160b59944e94fc5e9c14c30ccc87308#state","c-9160b59944e94fc5e9c14c30ccc87308#limits","c-9160b59944e94fc5e9c14c30ccc87308#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-22T15:25:58Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T16:04:34Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T16:17:43Z","reason":"Extracted selectActiveReadOptions for both shipped descriptions and routed plain rendering through appendPlainModuleDescriptions; next_step_descriptions_test 2/2, next_step_evaluation_test 18/18, seam_review_fixes_test 67/67, CI 51105548351 green on Ubuntu and Windows (macOS queued)."}
complexity: "simple"
seal: {"metadata":"cbe16f14f4f4a03e195f9c63ed03ca5cd30600e518b1f717a06da3159f2bba6f","structure":"5f13ff02f74fdb0a4bdd9aef63c9c25bf2684e5590585214a01dfc76f137cc4b","Triage":"a1c4bf58a3f937cb22f66cc8b436f78d64a29b6c382af9b3c23348856a4f3f83","Design detail":"1f770f59d1e88019ecc40bb4685f8f5a30f3a3e98eccc4557ced7cd9b082bec3","Work":"369fe8b073b92bce5bb006021951f8d4be06a0fcea1af9bba2eb107c69f6c977","Acceptance":"cc63b3a4461193b93c179ae0e215d8da679fd1ac33b4bff52e548e93f5308558","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Separate active reads from transition checks in both shipped descriptions. Share plain field rendering without changing waiting output. Count calls and check existing output cases.

## Triage

components: yes | lib/src/discovery.dart:799 | Guidance, readiness and shipped descriptions must agree on what was checked.
state: no | lib/src/graph_eval.dart:333 | No write, event, replay or digest change.
concurrency: no | lib/src/engine.dart:1252 | Use the current snapshot and existing preview. No shared state or lock change.
boundary: no | lib/src/modules/default/shipped_modules.dart:92 | No public module API, new permission or handler input.
volume: no | lib/src/discovery.dart:1857 | Replace repeated walks within existing bounds.
harm: no | lib/src/discovery.dart:1633 | Bad advice wastes work or leaves it unfinished. The command still enforces every check.

## Design detail

context: c-9160b59944e94fc5e9c14c30ccc87308#context
decisions: c-9160b59944e94fc5e9c14c30ccc87308#decisions
interactions: c-9160b59944e94fc5e9c14c30ccc87308#interactions
state: c-9160b59944e94fc5e9c14c30ccc87308#state
limits: c-9160b59944e94fc5e9c14c30ccc87308#limits
verification: c-9160b59944e94fc5e9c14c30ccc87308#verification

## Work

Separate active reads from transition checks in both shipped descriptions. Share plain field rendering without changing waiting output. Count calls and check existing output cases.

## Acceptance

- Prime and show agree with take and next when a matching negation wins before a crash. A handler that might win keeps the action conditional. No snapshot reader invokes it or visits a later edge after a possible winner.
- A definite miss or crash after an unknown rules out that edge for items and parents. With no fallback the action is unavailable. A refusing handler can skip a same-edge crash and reach an open fallback. A definite crash stops selection even under negation.
- Next previews once and preserves the actual refusal. If a handler refuses and the following edge crashes, next reports that crash. For sole open work refused by a gate or handler it returns exit 0, null item, item ID and first unmet reason. Guard failures keep their existing text without an added ID. Keep reason priority and fatal error codes.
- A non-active destination leaves next with a neutral reason naming the open item. Live executable work never counts as closed. A winning edge over budget stops before a free fallback. Prime and take agree on workflow.loop_limit, show reports the limit and next names the item and limit.
- Closing the last child succeeds. A first-edge crash before a passing parent fallback produces a prerequisite on the write and in next's waiting parent list. The parent command fails with modules.check_failed and does not advance.
- Prime checks a live candidate once per decision. Waiting descriptions do not repeat transition checks. Shared plain rendering preserves existing output including waiting details. Default output stays unchanged. All compatibility and scope limits above hold.

## Notes

None.
