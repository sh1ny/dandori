---
format: 3
id: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
kind: "story"
status: "open"
summary: "Run plan review through registered rules"
parent: "e-f6d0b9d8f6e0d905c55ffd43876d1a0f"
depends: []
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:15Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T22:39:47Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"f1209cce85392ae083b61a75d71ad90b62b526ac","red":"Explicit review and prefix loads reject modules. Section validation needs module types. The synthetic comparison suite cannot load compare_workflow_replay.dart yet.","files":[{"path":"test/seam_comparison_test.dart","mode":"100644","blob":"b6b69d889f8f201a95fd4fcbd7cdf12bb41a9172","bytes":2501,"sha256":"c2772c5985bf47f9f7ee516da60b54079a4f0e9b38c71adeed036b297081fea7","task":"t-d6b8e1fd2a4f2f0bdafb39947c472f48","introduced":true},{"path":"test/seam_prefix_test.dart","mode":"100644","blob":"1f30703ad31edad28c2aa102258cbd9985939823","bytes":2456,"sha256":"c19c892b88d071a44cc534dbe51e12c8c772d02eec48f8762ea52cdf0adb1734","task":"t-d6b8e1fd2a4f2f0bdafb39947c472f48","introduced":true},{"path":"test/seam_review_test.dart","mode":"100644","blob":"7d468aa81efe6370d383dcc30bb007bb1d0bf25b","bytes":4219,"sha256":"852855e1fd5c736975d89337091e7c721f992127411cee6fe07498dfbab74bc6","task":"t-7a910d582707fc4346cbd0b34d8a2710","introduced":true},{"path":"test/seam_section_test.dart","mode":"100644","blob":"cd539f3d506719fdc2b173d4d045efc6a9c26403","bytes":2948,"sha256":"9f20356430fa3269d421b2030b300a3225a08a9adde28b7e4768a4f4ecdaf680","task":"t-1bc3506a89e1d92a4a5049127d9e8286","introduced":true}],"manifestDigest":"fd6a47f482220a5c5edded7e30fe1a2946a95bf65acc03f043f123ba8e279b8a"}}
  - {"action":"approve-test","to":"open","person":"sh1ny","agent":null,"channel":"terminal","at":"2026-12-21T22:53:48Z","approval":{"provider":"terminal","subject":{"workflow":"dandori-default","transition":"story-v3-approve-test","purpose":"test-replacement","id":"s-8a0c87cbbe008c31bb98b6a8ade8c8f0","owner":"sh1ny","revision":"a19c5903c7280e6f7fb6d5f048b84aae33da9f48a0089ef1b9c8b3579a1319f7","manifestPosition":2,"manifestDigest":"fd6a47f482220a5c5edded7e30fe1a2946a95bf65acc03f043f123ba8e279b8a","path":"test/seam_comparison_test.dart","mode":"100644","oldDigest":"c2772c5985bf47f9f7ee516da60b54079a4f0e9b38c71adeed036b297081fea7","commit":"f1c35c604cc672caf8260cd0c5f0c8133c968111","newBlob":"20e9b8c3e06ae5d2db800390293401baab3257fc","newDigest":"b28b46fed963a4a791f22e8f0f9e979bfa3a38f270ecacc93b517c006518e754","reason":"Reject incomplete duplicate and divergent replay comparisons"}},"reason":"Reject incomplete duplicate and divergent replay comparisons","report":{"manifestPosition":2,"manifestDigest":"fd6a47f482220a5c5edded7e30fe1a2946a95bf65acc03f043f123ba8e279b8a","path":"test/seam_comparison_test.dart","mode":"100644","oldBlob":"b6b69d889f8f201a95fd4fcbd7cdf12bb41a9172","oldDigest":"c2772c5985bf47f9f7ee516da60b54079a4f0e9b38c71adeed036b297081fea7","commit":"f1c35c604cc672caf8260cd0c5f0c8133c968111","newBlob":"20e9b8c3e06ae5d2db800390293401baab3257fc","newBytes":4531,"newDigest":"b28b46fed963a4a791f22e8f0f9e979bfa3a38f270ecacc93b517c006518e754","grantDigest":"5c51a39b7c87da678f0c52bd092a64a96164534738347a73029b15f534aff18e"},"assurance":"attested"}
seal: {"metadata":"0cb67fd4ee0e611cc27525feeab6af3bc1d11eefab0b6abacc672eb909358c9a","structure":"55280ecd36e5d06408d09a51d002ba5511de7704b4583f86f192902e80051ba3","Scenario":"3c0113a1b1c07569bb3a60d45a587450f2400afad8b36d4c04d220cf508bacd9","Acceptance":"5ea035d4f638a2aebbe40d67771ab5f938183233fe590722d4111afced7ff434","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Run plan review through registered rules

## Scenario

An owner must get the same verdict, evidence and locks after the rules leave the engine.

## Acceptance

- Live writes and offline replay agree at every prefix. Questions, pinned cycles and independent decisions survive the move.
- A malformed desk code fails create, edit, import and decode. Valid bodies round trip with their original bytes and revision.
- Blocking questions prevent a pass and invalidate locked history under their distinct rules. Nonblocking rows and None. still work.
- A standalone custom cycle needs no reviewer. Missing bindings fail. The first submission pins one limit and replay preserves unpinned legacy budgets.
- Renamed evidence and legacy reports still work. Self-review, bad citations and unresolved blockers refuse without writes. Change and plan histories retain their locks.
- Both inventories and all prefixes match. Missing state or rows cause nonzero exit with ID and position. Report SHAs, digest and counts without modifying the checkout.

## Notes

None.
