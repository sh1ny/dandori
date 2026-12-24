---
format: 3
id: "s-75a504d9c81137969d1fd9f18a5b8f12"
kind: "story"
status: "open"
summary: "Move the remaining step and risk settings without changing pinned results."
assignee: "sh1ny"
parent: "e-ddfe68bc4212c0921bccf897043f6548"
depends: []
design: ["p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#hosts","p-2664e1516242c8c1aabd54672b412906#errors","p-2664e1516242c8c1aabd54672b412906#state","p-2664e1516242c8c1aabd54672b412906#interactions","p-2664e1516242c8c1aabd54672b412906#changes","p-2664e1516242c8c1aabd54672b412906#permission","p-2664e1516242c8c1aabd54672b412906#verification","p-2664e1516242c8c1aabd54672b412906#split"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:09:05Z"}
seal: {"metadata":"f5e7b405a0934f42be77218872070b396aa85f7c8f3e24b2e38f70c6d3b5146f","structure":"7b83d7708b4e2c02b00fca11929391aa40210d736b5fcf0cfe957a9c58526e2c","Scenario":"ceb40e1e131ec47008b590fc32498435026176d5840f50ef530891c695f584e1","Acceptance":"b22e41a4559ee164c9ddb82ba6834e849e07abe68b7f306ae87a1c0cc87375d4","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep review and risk settings with the selected modules

## Scenario

A workflow author reuses the names or selects shipped review. A host reopens pinned work after changing the settings.

## Acceptance

- Start code only after the list story finishes. Deliver the remaining accepted settings, reader, host, comparison and patch changes. Document every changed answer.
- Before review compare generated workflows and patches, check captures and imports and account for every difference. Keep the approved deletion the only locked edit.
- Apply Design#verification to the integrated PR: frozen replay and graph with zero differences, CLI check, CI on three systems and final size recount. Report SHAs, inventory and counts.

## Notes

None.
