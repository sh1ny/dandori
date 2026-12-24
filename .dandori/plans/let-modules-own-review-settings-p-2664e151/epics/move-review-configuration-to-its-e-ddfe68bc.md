---
format: 1
id: "e-ddfe68bc4212c0921bccf897043f6548"
kind: "epic"
status: "done"
summary: "Keep review settings and list edits with their selected owners."
assignee: "sh1ny"
parent: "p-2664e1516242c8c1aabd54672b412906"
depends: []
design: ["p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#limits","p-2664e1516242c8c1aabd54672b412906#split","p-2664e1516242c8c1aabd54672b412906#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:08:59Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T22:31:47Z","reason":"Both stories passed code review and are done. The default module owns review settings, and list edits follow the owning module's declaration."}
seal: {"metadata":"f738b5018d957d1761307f04fc6f0a0aa0ba318a3fd8dd831c202b708cdc9b0f","structure":"2fac3fc4e6f32f91cb27591450a1cef7b48e4747df9dd0f557e406da1ea60466","Outcome":"2cdd938d9f1bce682a9a057eb0137f34dc443fbc1b233a8749643a29c4cf72bd","Acceptance":"71078a42edeb05e1e03b4c9fcbf5927e63f7a520285ac00e7dc40cac21bb54dd","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Move review configuration to its owners

## Outcome

Workflows choose which settings and list edits exist. Shipped review keeps its decisions, history and locks.

## Acceptance

- Review and finish the list story on its reviewed code before starting the settings story's code. Follow Design#limits throughout.
- Keep core independent of shipped policy and within Design#split. Leave C.iii and III out.

## Notes

None.
