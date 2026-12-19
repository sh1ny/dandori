---
format: 1
id: "e-fe7c4b8be617185790033820a3a5da92"
kind: "epic"
status: "done"
summary: "Release and review small changes from one proposal"
parent: "p-8e99bde27b999c3601b6ac8830c1bb81"
depends: []
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#decisions","p-8e99bde27b999c3601b6ac8830c1bb81#modules","p-8e99bde27b999c3601b6ac8830c1bb81#promotion"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:54:33Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T21:39:22Z","reason":"All child stories passed code review and CI on Windows, macOS, and Linux."}
seal: {"metadata":"4cc96f8f3cc445a02d24d0e7497a1dd81ec2fc417360d5ca952c0e153c988247","structure":"f09ddf1376157630beb31d475ab78a68d7668090bccd54da20b37e4e56ab0bf6","Outcome":"5129dd30ecc780fb0afe8439975b49000efad29685c701b0158df3dc3502290d","Acceptance":"a1e6c279ec4f1beedca9a4841928beb049ea421978516a4a984dd22f144cdd23","Notes":"2198bca3919037e65f98aed6b73dc594ae4400df554c4c6e54c9c3abe6561272"}
---
# Release and review small changes from one proposal

## Outcome

Give a small fix a direct reviewed path without copying its description into another plan or story.

## Acceptance

- One to three generated tasks receive one combined code review.
- The selected policy controls acceptance and the CLI exposes the relevant skills.

## Notes

Use the CLI for every record change.
