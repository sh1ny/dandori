---
format: 1
id: "e-654068eb178b6ad957b778776c3a963a"
kind: "epic"
status: "done"
summary: "Make review and approval evidence part of the selected workflow"
parent: "p-300f69905e03abb1b3a1723dcb95bbdf"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#workflow","p-300f69905e03abb1b3a1723dcb95bbdf#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:15Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T17:07:01Z","reason":"All 7 stories in epic e-654068eb passed independent Opus review and unfiltered 3-platform CI (latest run 50514452122 at 120468b, https://github.com/sh1ny/dandori/actions/runs/50514452122). Default code review, triage, approval channels, workflow skills, and patched publishing cycle are verified on Ubuntu, Windows, and macOS."}
seal: {"metadata":"4f4e4b7bb3ca7d168bd163b124861a4b1d3d1491ef5da4c4506163223b2b64e7","structure":"4519773a0c256e488bc6308a97e1d19586759068f92be1c59e5648f86957df69","Outcome":"6a58415bebd04f5ba7243e899a1c69a30040ba4502f3f591e81bc59b69fc9223","Acceptance":"56b565f5e1b0174eb39a23842fd8de5a966c52b493d5f8a77a1412f2593f3199","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Make review and approval evidence part of the selected workflow

## Outcome

A host can hand off work, collect independent verdicts and close only the code CI exercised. A different workflow runs without software-specific conventions.

## Acceptance

- The default path records coverage, findings, owner channel and tested code through closure.
- The patched publishing cycle works on all three platforms. Every story has independent review and green CI evidence before closure.

## Notes

None.
