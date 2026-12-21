---
format: 1
id: "s-f21521a642bb249a581dad27a7bfc040"
kind: "story"
status: "done"
summary: "Decide review rounds and prove the tested code"
parent: "e-654068eb178b6ad957b778776c3a963a"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#cycle","p-300f69905e03abb1b3a1723dcb95bbdf#reports","p-300f69905e03abb1b3a1723dcb95bbdf#finish"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:52Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T16:57:07Z","reason":"Opus round 3 passed at fce4f9c with green 3-platform CI run 50513144885 (https://github.com/sh1ny/dandori/actions/runs/50513144885)."}
seal: {"metadata":"5aac2db6b97ba937f9c5a93e147fcbffb63efe13bad6a59b7fb9a6db3f7525da","structure":"6bb4866d01677328f1a8e2d53904327a1c69fc465260adf64aa9bc2dbd11ffc5","Scenario":"2e58671297e3975380597d04d3c39085d53ccc477847c7d78dc1cd9eda676711","Acceptance":"c204bdb65c7ec48e8d757f9e71d4181f0f75528d4d39e70292a16f97740d19e4","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Decide review rounds and prove the tested code

## Scenario

A lead returns one set of independent reports, hands off after the limit and closes against a successful run.

## Acceptance

- Findings, advice, decisions, handoffs and passes survive restart. Changed code invalidates eligibility.
- CI identity matches the reviewed tree. No live story lets the epic finish.

## Notes

None.
