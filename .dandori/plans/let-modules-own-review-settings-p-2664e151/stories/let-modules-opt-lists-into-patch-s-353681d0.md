---
format: 3
id: "s-353681d04a9a77658a2c288579602d01"
kind: "story"
status: "open"
summary: "Declare editable fragments and migrate reviewers."
assignee: "sh1ny"
parent: "e-ddfe68bc4212c0921bccf897043f6548"
depends: []
design: ["p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#decisions","p-2664e1516242c8c1aabd54672b412906#changes","p-2664e1516242c8c1aabd54672b412906#errors"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:09:01Z"}
seal: {"metadata":"41e810a4bb319d4a1a4449cff6ca3840afd506e62473378fa85cf002b188ea32","structure":"cb1d08f38f66771a7d66762a1e6adfcc4aa3944552fb924fa1d49781da46b485","Scenario":"d89e45ba0ac833883f3dd82a03d53bdc895e1adb6cff07dee2b16edf035c3a82","Acceptance":"60e08252fe56ae2afda16f6c0d81e4c8fe502a3aabaa3d7e88cd6dc30d872a7a","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Let modules opt lists into patching

## Scenario

An author patches reviewers and attachments, or a differently named list, without opening unrelated fragments.

## Acceptance

- Deliver the list and reviewer portions of Design#decisions, #errors and #changes through composition, disk and setup. Document the bool and migration.
- Review and finish on the reviewed code before another story changes code.

## Notes

None.
