---
format: 1
id: "t-d1cadd43688861002a03c2c31f92ce37"
kind: "task"
status: "done"
summary: "Install and recover project-local workflow skills"
parent: "s-896c77be365303d72a0a610359e5ec60"
depends: ["t-de0e54c94a770986d5f56e9bdddc40c5"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#setup","p-300f69905e03abb1b3a1723dcb95bbdf#skills"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:05Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:34Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:19Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:05:13Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:05:18Z","reason":"Code landed in 9bca4ff and 2e7c7fb before start was recorded due to coordinator ordering instruction; Opus passed s-896c77be at 2e7c7fb in round 2; CI run https://github.com/sh1ny/dandori/actions/runs/50495477986 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"56adc421a075167fcbac8ae67e2a66f9052d5946cc5e8e7ed310c5f1bccf19d9","structure":"f620361e83a4ae608637f5a868e19051b06750d08d917cde3e7788417e7d640c","Work":"4110152217da7df9b6c961fc282bd2aabdcb513fad71f1a50207eaa2f73827c2","Acceptance":"02b4a280ee24e9bce9005ac1d0fa5d65fce59925359bbc9526f2c3739d07225d","Notes":"7e7d04fd20290e3f7e6c89d6c159527f59a6772708073ef705d5b5968de003af"}
---
# Install and recover project-local workflow skills

## Work

Add setup with repeatable targets, preview and JSON. Preflight both deduplicated roots, stage pinned resources and journal publication independently of development skills.

## Acceptance

- No provider, network or record is required. Four agents share two roots. Repeat is quiet, upgrade, removal, missing copies and interrupted publication recover safely.
- Never overwrite local edits, unexpected files or linked destinations. Use the composed resources, not default skill names.
- As part of this task remove only the pending tag from `test/workflow_setup_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/workflow_setup_test.dart` and supporting fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling. Inject a publication fault after one completed root. Check the failure identifies that root, edits survive a refused recovery, the next setup resumes the journal and another run writes nothing.
