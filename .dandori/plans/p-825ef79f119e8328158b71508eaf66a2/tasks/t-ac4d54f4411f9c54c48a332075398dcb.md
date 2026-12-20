---
format: 2
id: "t-ac4d54f4411f9c54c48a332075398dcb"
kind: "task"
status: "done"
summary: "Use one locked snapshot and shared structured guidance to group agent work, personal decisions and unmet prerequisites."
parent: "s-2739e0a6e50955aa25245ee9fe737292"
depends: ["t-57d3e85102b45e40fbec44c4567a6960"]
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification","p-825ef79f119e8328158b71508eaf66a2#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:09:15Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:40:20Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:48:58Z","reason":"Extracted structured next-guidance selection in discovery, projected live work into agent/personOnly/waiting with read-first, breakdown, role/identity and safe plain rendering, and verified CI green on run 50632999775 (b2701fb)."}
complexity: "complex"
seal: {"metadata":"12086d490532b7057c39862cb9393d16aa68f19c373ec0e4f95bfd66c960dc54","structure":"d374cd2d8423744f1ef029575107d16bf4eab13689ff211504d1afb0efd17beb","Triage":"07786ed8b710460e14b502c5fd6df1c877b1c63583eba023f8b9267effafad72","Design detail":"8ea25a43cb043bf3af0772e9b555b86e5b09510a337abf0fb0085918ac4fd38e","Work":"63af8a3efa3ebd6920d7a8c05220fe684042d24bbb674a93eca5ded703fa15f5","Acceptance":"495627ef5800586a03b181810a6e6412243d2768a98cafb65834d7b63b3f6633","Notes":"69c51c53a02b7f0a5803ff54dc81c2c5c81bc49c2380c6075e5560659e612597"}
---
# Project live work and conditional handoffs

## Triage

components: yes | lib/src/discovery.dart:442 | CLI and show need one candidate selection.
state: yes | lib/src/discovery.dart:442 | Replay fixes the creator and reviewer roles.
concurrency: yes | lib/src/discovery.dart:442 | Read a single consistent graph.
boundary: yes | lib/src/discovery.dart:442 | Workflow commands differ by project.
volume: yes | lib/src/discovery.dart:442 | Avoid repeated show expansion.
harm: yes | lib/src/discovery.dart:442 | An incorrect route can impersonate an owner.

## Design detail

context: p-825ef79f119e8328158b71508eaf66a2#context
decisions: Keep ordered choice private to discovery and render independently.
interactions: Use next.command for the workflow command name, next.argv for its argument list without executable or command, and next.terminal for the terminal boolean. A nonactionable row may give a show lookup, never a blocked mutation.
state: Use replay and effective roles; never infer agent identity from a name.
limits: One snapshot per briefing; no external actions or repair.
verification: Compare mixed and patched workflows, read packets, blocked tasks and ownership against native JSON.

## Work

Implement the complete interactions contract in discovery and prime with the configured graph and registry. Include conditional routes, read alternatives, approver restrictions, child creation only when permitted, required inputs and safe plain rendering. Preserve existing show and next semantics. Rebase after guarded commit and review semantics; consume their actual subtree diagnostics, code review state and reviewer choices; repeat pending-release and changed-round fixtures before merging.

## Acceptance

- Live tree rows occur exactly once with current revision, Next and nullable Skill. Review reads precede verdicts; passed plans route only to the owner.
- Honor renamed commands, loops, multiple edges, terminal checks, fixed pairs, different assignees and unmet checks. Do not invent evidence or repair generated children.
- Invalid global data fails closed. Suppress isolated damaged subtrees only when supported by the merged reader. No prompts, writes, comparison calls or repeated snapshot loads.

## Notes

Baseline: test/prime_projection_test.dart. Follow the epic review and release gates.
