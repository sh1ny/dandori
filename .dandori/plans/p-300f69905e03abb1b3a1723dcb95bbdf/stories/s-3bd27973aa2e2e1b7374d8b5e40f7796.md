---
format: 1
id: "s-3bd27973aa2e2e1b7374d8b5e40f7796"
kind: "story"
status: "done"
summary: "Choose design depth from inspected code"
parent: "e-654068eb178b6ad957b778776c3a963a"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#levels"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:42Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:27:33Z","reason":"Opus passed story s-3bd27973 at c3cc9e2 in round 1; follow-up commit a625d2f only moves triage answer words and tier names into workflow data and removes unused levelByRank; CI run https://github.com/sh1ny/dandori/actions/runs/50492886736 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"54c8d72f468e7b2aa61e993ddc98b304703b17c433633be82502648e3ac83a66","structure":"e507067cb76fe4c43e832d4bd67e91c7d2af8c4b388a03e34d768c637ebd916d","Scenario":"169b9516c2e69a7d816326e61173830aaac02e28c0661a3dd5091e00e8a755b9","Acceptance":"3f355cd6b4c3b738ce9f49d37f93bb39095e60922a6aa1960fc42cb172952637","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Choose design depth from inspected code

## Scenario

A planner records risks before review and again for each task, without requiring every task to repeat the whole proposal.

## Acceptance

- Light and full plans lock the correct blocks. Tasks validate local detail or links and expose immutable complexity and derived risk.
- Older records stay readable without inventing triage.

## Notes

None.
