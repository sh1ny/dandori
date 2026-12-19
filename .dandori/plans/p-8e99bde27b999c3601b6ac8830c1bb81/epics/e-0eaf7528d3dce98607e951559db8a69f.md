---
format: 1
id: "e-0eaf7528d3dce98607e951559db8a69f"
kind: "epic"
status: "done"
summary: "Protect planner tests throughout code review"
parent: "p-8e99bde27b999c3601b6ac8830c1bb81"
depends: []
design: ["p-8e99bde27b999c3601b6ac8830c1bb81#tests","p-8e99bde27b999c3601b6ac8830c1bb81#exceptions","p-8e99bde27b999c3601b6ac8830c1bb81#limits"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:53:15Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T21:39:13Z","reason":"All child stories passed code review and CI on Windows, macOS, and Linux."}
seal: {"metadata":"dc961166f4fd24fb3d9ee976c8e04d9559f35ff2dc5b043abe5e90890c3afdd6","structure":"809e781b93bb9d0ad651ed96e48f59f8efe05dd7b78c0586390b4de8c267ec1e","Outcome":"9cda15c2c6a4d220c5612763bdc6c67a1a470baf4c88c3f058577aeea27e321b","Acceptance":"f4ca08235557ff06274b9704aa0519a05aed9db11d7c6ee570b104e5d90cfc43","Notes":"2198bca3919037e65f98aed6b73dc594ae4400df554c4c6e54c9c3abe6561272"}
---
# Protect planner tests throughout code review

## Outcome

Review a story against the tests the planner committed, including rewrites and approved corrections.

## Acceptance

- New stories refuse unprotected starts and unapproved test changes through finish.
- Older work completes without migration.

## Notes

Use the CLI for every record change.
