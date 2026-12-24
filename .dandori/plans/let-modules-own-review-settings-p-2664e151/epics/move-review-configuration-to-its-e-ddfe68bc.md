---
format: 1
id: "e-ddfe68bc4212c0921bccf897043f6548"
kind: "epic"
status: "open"
summary: "Keep review settings and list edits with their selected owners."
assignee: "sh1ny"
parent: "p-2664e1516242c8c1aabd54672b412906"
depends: []
design: ["p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#limits","p-2664e1516242c8c1aabd54672b412906#split","p-2664e1516242c8c1aabd54672b412906#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:08:59Z"}
seal: {"metadata":"2c9283e05a9235da738f7247988a1b10258b5b429e6d78ee25d9fcceb54b0e5a","structure":"2fac3fc4e6f32f91cb27591450a1cef7b48e4747df9dd0f557e406da1ea60466","Outcome":"2cdd938d9f1bce682a9a057eb0137f34dc443fbc1b233a8749643a29c4cf72bd","Acceptance":"71078a42edeb05e1e03b4c9fcbf5927e63f7a520285ac00e7dc40cac21bb54dd","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Move review configuration to its owners

## Outcome

Workflows choose which settings and list edits exist. Shipped review keeps its decisions, history and locks.

## Acceptance

- Review and finish the list story on its reviewed code before starting the settings story's code. Follow Design#limits throughout.
- Keep core independent of shipped policy and within Design#split. Leave C.iii and III out.

## Notes

None.
