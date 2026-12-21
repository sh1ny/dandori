---
format: 1
id: "t-4517ce11af7ac627c8722018e09b809c"
kind: "task"
status: "dropped"
summary: "Hand each selected reviewer only the right changes"
parent: "s-ee1501bee8d09146d691cd215fd11476"
depends: ["t-610dd1ee0b280384344e41bac27c8b1b","t-53e6013851c7be5642d8676ebb2f8087"]
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#reports","p-300f69905e03abb1b3a1723dcb95bbdf#candidate","p-300f69905e03abb1b3a1723dcb95bbdf#reviewers","p-300f69905e03abb1b3a1723dcb95bbdf#skills"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:17:23Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-19T12:40:55Z","reason":"Owner chose on Orca item 554 to drop and recreate this task so its dependencies match what its tests need (breakdown review round 1); Ormy records it for the owner."}
seal: {"metadata":"0f800a7ad3f57e1ef9b058c62c0bfa515f04fb76b1dc612e7ad69b1646807cba","structure":"e6fa5d568166caa21128b55cfb7376c58a7cbc7ee964e9047c8fe0bdce046b83","Work":"e86e5318284225eadb05213e22c0910245f3ac2362c86b5a26b1534af4881258","Acceptance":"4c8c042cef42c120ba1a9f2cadf77fc9743bfb9090f33e18032299d3824a4007","Notes":"567289926b94ba70a2adff7a9a78615b5c9e6fe17b77f0eec8ab28bcfccc349c"}
---
# Hand each selected reviewer only the right changes

## Work

Implement code-review listing and targeted packets, with declared read arguments and pinned identity. Reconstruct comparison text from Git and reject drift or missing objects.

## Acceptance

- First packet covers cumulative changes. Later packets use last completed comparison and prior findings, never abandoned attempts or unchanged source. Persisted instructions survive patches.
- Show role pins, reasons and skill at handoff using bindings, with no model calls.

## Notes

Astra locks `test/review_packets_test.dart`, `test/review_selection_test.dart` and their fixtures. Do not edit them. Bring evidence of a wrong test to Astra and the owner for a ruling.
