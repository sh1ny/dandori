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
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T19:02:14Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"b93457bf49c1fde67dc75c8bda7026ea64cf307b","red":"Steps: 9 pass, 53 fail; hosts: 9 pass, 6 fail. Step settings are not module slots and supplied overrides escape validation. Raises: 11 pass, 50 fail. Rule ownership, decoding and comparison still use core settings. All 8 history controls pass.","files":[{"path":"test/seam_review_history_test.dart","mode":"100644","blob":"36491eb059884de698f9595dbd0384833a7cf12b","bytes":14714,"sha256":"fdd5ad7c58a80b68ff97ae4994f8df46f467de7b28ba690a3f828f4e72b93839","task":"t-09fcb770e8dd69601d0608fc84f9ea06","introduced":false},{"path":"test/seam_review_hosts_test.dart","mode":"100644","blob":"f1a61c3dc3d602ee3bcd27aad92be531ea52e83b","bytes":15045,"sha256":"b20d99d481638302a5a4753cee9c81963053881b4180f544a4d6ee2efb46a838","task":"t-09fcb770e8dd69601d0608fc84f9ea06","introduced":true},{"path":"test/seam_review_raises_test.dart","mode":"100644","blob":"a1c46b5bce882e16f8d387411b35ab2921075612","bytes":26784,"sha256":"c72b91a2be2dd66815f6ddb8fbd3d85ac11411ebd47edf34deeea0b0ad59a32c","task":"t-5d550cd44f78651c6937071490941f65","introduced":true},{"path":"test/seam_review_steps_test.dart","mode":"100644","blob":"36c7030dc4f84bf901b01400d10c8a9b4f35d89c","bytes":17928,"sha256":"07b3a78d3512650f3bd5a9ae33602fe1dd0a2ad3c0a653d7df8c189ed7c8cb1f","task":"t-09fcb770e8dd69601d0608fc84f9ea06","introduced":true},{"path":"test/support/seam_review_host.dart","mode":"100644","blob":"5e6c29727c381ffbcd59e94d7e26f254a236bde8","bytes":4229,"sha256":"81246641b825159c6dcf5ca6fae824f4cf61f56a4a80c40b54715abc94f21def","task":"t-09fcb770e8dd69601d0608fc84f9ea06","introduced":true}],"manifestDigest":"c65670794b7241855f38162e1eda2402b08d9c3814270a6a97bb6d38f21bc4c2"}}
seal: {"metadata":"f6987eba4eb5b06d123c84c21c8e165cc7aff45ad1fe18cce4582e8c05a41159","structure":"7b83d7708b4e2c02b00fca11929391aa40210d736b5fcf0cfe957a9c58526e2c","Scenario":"ceb40e1e131ec47008b590fc32498435026176d5840f50ef530891c695f584e1","Acceptance":"b22e41a4559ee164c9ddb82ba6834e849e07abe68b7f306ae87a1c0cc87375d4","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
