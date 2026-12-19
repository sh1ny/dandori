---
format: 1
id: "t-ae07b7b7556afa7db652c736b0e986c0"
kind: "task"
status: "done"
summary: "Hand each selected reviewer only the right changes"
parent: "s-ee1501bee8d09146d691cd215fd11476"
depends: ["t-610dd1ee0b280384344e41bac27c8b1b"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#reports","p-300f69905e03abb1b3a1723dcb95bbdf#candidate","p-300f69905e03abb1b3a1723dcb95bbdf#reviewers","p-300f69905e03abb1b3a1723dcb95bbdf#skills"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:22Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:43:45Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T15:06:55Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T15:15:30Z","reason":"Implemented code review listing and role packets reconstructed from Git objects verified against pinned submission receipt in dae554e; CI run 50503401017 green on all three platforms."}
seal: {"metadata":"87f8302f89525cc4752ae401c4ce08226a58b8d6dfe9eaf6628df85345f419c8","structure":"e6fa5d568166caa21128b55cfb7376c58a7cbc7ee964e9047c8fe0bdce046b83","Work":"e86e5318284225eadb05213e22c0910245f3ac2362c86b5a26b1534af4881258","Acceptance":"b79ac1460378f3c5d6c08cb838b317b0f277447df25e90968a3d404d166471fa","Notes":"255efa401da551f45edeccf99974e5e51dc5357f59626ae0310ec50849585a12"}
---
# Hand each selected reviewer only the right changes

## Work

Implement code-review listing and targeted packets, with declared read arguments and pinned identity. Reconstruct comparison text from Git and reject drift or missing objects.

## Acceptance

- First packet covers cumulative changes. Later packets use last completed comparison and prior findings, never abandoned attempts or unchanged source. Persisted instructions survive patches.
- Show role pins, reasons and skill at handoff using bindings, with no model calls.
- As part of this task remove only the pending tag from `test/review_packets_test.dart`. This tag removal is the sole exception to the test lock. The code reviewer checks removal and that CI runs these tests.

## Notes

Astra locks `test/review_packets_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling. Verify first-round packets here. Later-round packet reconstruction from completed requests is exercised with verdicts.
