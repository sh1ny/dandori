---
format: 1
id: "e-f6d0b9d8f6e0d905c55ffd43876d1a0f"
kind: "epic"
status: "done"
summary: "Run the selected workflow without implicit review policy"
parent: "p-d0bf49b2c86dc49aeb7b1bb87ff6be87"
depends: []
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:08:41Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Ormy","channel":"cli","at":"2026-12-22T14:40:52Z","reason":"All three stories are done after Opus 5.6 code review. PR 19 merged as a52d80a. CI run 51071442616 is green on Linux, macOS and Windows at the last code and test commit 1ea7bff. Replay comparison: 220 records, 1019 prefixes, 0 differences."}
seal: {"metadata":"3c9031fc4346a8730cb59c2a255fb01bdf6b642fca2ba061248f778b25f27200","structure":"3869804d34b6ef4c4b68bb5bc631ecb5576638c127ef4a8b2c3fd94250b852a5","Outcome":"70724cba56cfdb747f6655ceb99e59fad3b01cb6e4fee4e864cf3bee9684631a","Acceptance":"ed13082d4840393f52aea165f9d861961afe1e09a1380f23443c67ba098971a8","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Run the selected workflow without implicit review policy

## Outcome

Hosts can install workflow modules. Plan review is the first shipped user alongside an independent editorial fixture.

## Acceptance

- Explicit selection isolates both runners. The v1 host preserves omitted bindings and refuses untrusted or ambiguous configuration.
- Live writes and offline replay agree at every prefix. Questions, pinned cycles and independent decisions survive the move.
- Both workflows get their own guidance. The dependency check bars direct and transitive paths to the default implementation.

## Notes

None.
