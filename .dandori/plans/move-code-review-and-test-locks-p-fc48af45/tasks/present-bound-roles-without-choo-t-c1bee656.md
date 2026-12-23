---
format: 2
id: "t-c1bee6565e01daedd6eda2ead5533ba0"
kind: "task"
status: "done"
summary: "Use the selected transition and active read metadata in help, show, next, parent guidance, restricted actions and prime."
parent: "s-d71964872f140933aed29143750f4df3"
depends: ["t-52172b3d79077f6b0d52898d6d33d3a6"]
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#verification","p-fc48af457dd80ae8e80a065fa42f4231#imports","p-fc48af457dd80ae8e80a065fa42f4231#recheck"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:30Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T02:54:04Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T03:18:11Z","reason":"test/seam_role_guidance_test.dart passes 15 of 15. The unlocked test/seam_role_text_test.dart passes 58 of 58 and checks every hint a role can print. CI passed on all three systems at 6abd290 (run 51235088748)."}
complexity: "complex"
seal: {"metadata":"6a4e208dd097069c2281d5d2ca880bf2d515a4b343c67ade87bee6cdc7a64175","structure":"fd141cdd780e60d10c73a77ed5575705c7d3100b4e3b9cce5075e2bb4ff8cc88","Triage":"ec57d1a7688d98b6e9ee63b008e7af240281ec9b5f37c4f9b6d36608f8805ddb","Design detail":"bd17538ffff6722b070a87da577ed02c30464d3e2f1eba6bb2963d2e8e5cd8b5","Work":"c5ecec311fe6ca5da863860b9ff11e9646120d374fd014f135d4117dd693a4f8","Acceptance":"f59b3531ca42477cae13f1a1aa1d3bcab1eecb27986fd40eeb4587d3e3eadb3b","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Present bound roles without choosing another action

## Triage

components: yes | lib/src/discovery.dart:1816 | Keep selectActiveReadOptions in shipped descriptions and preview results in engine. Carry the bound ParentGuidance role.
state: yes | lib/src/discovery.dart:1816 | Preserve legacy labels, creator as author, breakdown author, new role IDs, placeholders, read choices, omissions and wire order.
concurrency: no | lib/src/discovery.dart:1816 | Read one immutable configuration per operation.
boundary: yes | lib/src/discovery.dart:1816 | An owner-only command must never invite an agent.
volume: yes | lib/src/discovery.dart:1816 | No repeated gate or provider calls. Keep escaping, grouping and the 8192-byte session limit.
harm: yes | lib/src/discovery.dart:1816 | Never offer --agent for root-owner or direct-person. Emit declared IDs and correct actor inputs, including creator agent and owner alternatives.

## Design detail

context: An owner-only command must never invite an agent.
decisions: Keep lock priority before snapshot evaluation. Preserve all ten custom-workflow changes on 4940054.
interactions: Keep selectActiveReadOptions in shipped descriptions and preview results in engine. Carry the bound ParentGuidance role.
state: Preserve legacy labels, creator as author, breakdown author, new role IDs, placeholders, read choices, omissions and wire order.
limits: No repeated gate or provider calls. Keep escaping, grouping and the 8192-byte session limit.
verification: Run test/seam_role_guidance_test.dart and the relevant existing seam suites.

## Work

Use the selected transition and active read metadata in help, show, next, parent guidance, restricted actions and prime.

## Acceptance

- Never offer --agent for root-owner or direct-person. Emit declared IDs and correct actor inputs, including creator agent and owner alternatives.
- Match 4940054 captures for show, ready next, waiting and parent hints, read choices, restricted actions, approval previews, absent and live prime and session structure.
- Keep seam_output, seam_guidance, prime_identity, discovery and both next_step suites green. Recount against the plan limits after the group.

## Notes

None.
