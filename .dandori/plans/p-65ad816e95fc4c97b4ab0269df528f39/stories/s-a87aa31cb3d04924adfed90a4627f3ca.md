---
format: 1
id: "s-a87aa31cb3d04924adfed90a4627f3ca"
kind: "story"
status: "done"
summary: "Make each change conditional on the actor, revision and prerequisites."
parent: "e-407b928e02414332b768472275c9109a"
depends: []
design: ["p-65ad816e95fc4c97b4ab0269df528f39#states","p-65ad816e95fc4c97b4ab0269df528f39#evidence"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:25Z","reason":"All four review-and-execution tasks completed, reviewed, and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"843972dc5dec1846ed793563db12f4b658a64aedc4814ba2e5e78112fe4554c7","structure":"6d7b2257d53763685a1792a793e4738122d5fbdb8dadb03559f6716bdac39e82","Scenario":"f2dddba2b0e8b7262839a319fd6d947a244e996f0104b89ce75f5c045a35beed","Acceptance":"aaacefc7717762c17a94500b41c5fe1a177bd3fa0a389f955a17751644888550","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Review a plan and finish its work

## Scenario

The author revises a draft, a reviewer passes it and the owner accepts. The assignee then works through its tasks.

## Acceptance

- A reviewer can return a proposal for corrections without approving it.
- Only the confirmed owner can accept. Only legal transitions persist, including edits that preserve status.
- The final handoff explains which parent can finish next.

## Notes

None.
