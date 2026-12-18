---
format: 1
id: "s-b9e0d5dd45926796ee45ede81b02b9c4"
kind: "story"
status: "done"
summary: "A reviewer ties a structured report to one submission and explains each failure."
parent: "e-2d444edbcd0ffd701f496f57e87c356a"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:24Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:08:50Z","reason":"Completed t-d373f00c and t-07e2c80a; review_packet_test.dart and review_report_test.dart pass."}
seal: {"metadata":"f91f4055b6344da7473407eb03ca4cafa10d0be1b069bec779f777c722d2b747","structure":"40edd36f9313b2d2ec0e0cb3e04abfc0342cf9918547deb2d2fafcf58f434644","Scenario":"2b9cf0181871b8ecfdcb817215e6d958100b15bdce9914b737fb290829eb74f1","Acceptance":"1a3d44a7bebe7c100420cb5fce39b6cb0247c75ece24e3167ba5a0bc14884887","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Record a checkable verdict

## Scenario

A reviewer ties a structured report to one submission and explains each failure.

## Acceptance

- The CLI rejects stale evidence and invalid verdicts.
- The same records replay after reopening the store.

## Notes

None.
