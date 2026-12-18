---
format: 1
id: "e-2d444edbcd0ffd701f496f57e87c356a"
kind: "epic"
status: "done"
summary: "Apply review policy through the default workflow while preserving existing plans."
parent: "p-df2e940137f2e6eb769d669433a77e72"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:35:56Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T19:05:22Z","reason":"Completed all three stories and all nine tasks (including t-6ffca0b6 workflow help) and addressed Opus story 1 review findings."}
seal: {"metadata":"9ee9f0e7a7933a2e2aa99800201e5dfffb519e5da8754c35c89256242103497d","structure":"4094dd242a80be2251a6654c113999159b60c66b8b00d6313503d11099619aff","Outcome":"4ac92903fac7ad4e4a7b2c83174dda46653d2006183652c2093f97e2f88edc58","Acceptance":"b7c6440b315925dd243bdd2039831b60a73909d00fd3ae9bceba28cd583e722c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep useful advice without extra review rounds

## Outcome

An author can fix a blocker without reopening the rest of the proposal. The owner sees advice before deciding whether to accept.

## Acceptance

- A mixed report preserves advice and sends only blockers or unanswered blocking questions back for changes.
- The next reviewer sees the diff and prior findings. A workflow without review needs no review commands or evidence.

## Notes

None.
