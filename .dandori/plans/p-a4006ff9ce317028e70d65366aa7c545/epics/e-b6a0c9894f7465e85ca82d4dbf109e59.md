---
format: 1
id: "e-b6a0c9894f7465e85ca82d4dbf109e59"
kind: "epic"
status: "done"
summary: "Publish decisions once and finish interrupted releases"
parent: "p-a4006ff9ce317028e70d65366aa7c545"
depends: []
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules","p-a4006ff9ce317028e70d65366aa7c545#sources","p-a4006ff9ce317028e70d65366aa7c545#scope","p-a4006ff9ce317028e70d65366aa7c545#stores"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:12:14Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:47:03Z","reason":"All three stories (s-598952bc, s-1ea78aef, s-d4193edf) completed with code review passes and three-platform CI green."}
seal: {"metadata":"a8788dfc7a7c1951858d62d92f91842d785309bc7fd3bf65f25b4efca2d71c19","structure":"9f42e465bbc9c43e7947b56976038d853653bde882a94c0fc3a9a45e8b11ed48","Outcome":"ea13e132df2924cc6500a7fb79d04cf975d3e614b0b52bc96fdf2ede56030c01","Acceptance":"864ef7e8d21d6facd4985c5918fa4a76bcf15c5edc5ad30633ef70174a1fb4ef","Notes":"3d0807b726b761b95c2a12dbc37f998128b01eb6efdd8d05f06c15be5d076f26"}
---
# Publish decisions once and finish interrupted releases

## Outcome

Keep every command on one guarded path, preserve existing record formats and leave unrelated work usable during repair.

## Acceptance

- Immediate and staged writes share exclusion and validation. A valid release prefix converges without a second approval.
- A nontransactional writer contract demonstrates safe handoff. No production backend, workflow edits or claims.

## Notes

Keep the accepted plan and its review evidence unchanged. Run targeted suites locally; require three-platform CI including these suites before closure.
