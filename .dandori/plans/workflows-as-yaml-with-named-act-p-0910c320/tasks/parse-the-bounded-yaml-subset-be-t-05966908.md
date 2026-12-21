---
format: 1
id: "t-0596690895fc3193893cccb0408f0bef"
kind: "task"
status: "done"
summary: "UTF-8 block and flow collections preserve quoted strings, canonical integer, null and boolean types, dates, leading zeros and yes as specified."
parent: "s-6e76383331b1d89d43e635bf9e4ad955"
depends: ["t-ae084251a886a3decd530f6cdb9315e0"]
design: ["p-0910c320facbdc077585ae2ad576586b#schema","p-0910c320facbdc077585ae2ad576586b#loading"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:52Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:01:22Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:03:36Z","reason":"Implemented strict bounded YAML subset parser in lib/src/yaml_subset.dart wired to parseWorkflowYaml; test/yaml_subset_test.dart passes (+16)."}
seal: {"metadata":"ae65825ed70e2fde096f22708958995581f9d5b8b78c5b255d2d65790bdb2089","structure":"97f310a024314165abcda45f82a97b031a9c2abbb47d02aa3ecb891ec337d688","Work":"f5f8f5dc39cfeb9089cb03e45869f86b818dd2d166d7a6103bd2131f243a8c3a","Acceptance":"b0f575853a5e47592b0aaa282fc9600540997b2a7b0c8e015b18fec753a2b176","Notes":"c8ca8ada6f4ff5af9e37b1e609628f5fac262af785908cdca760b0984dd318c1"}
---
# Parse the bounded YAML subset before implicit conversion

## Work

Build a small owned subset reader using public APIs, not private package:yaml internals or post-conversion tag guesses (advice 1.4). Preserve locations for validation.

## Acceptance

- UTF-8 block and flow collections preserve quoted strings, canonical integer, null and boolean types, dates, leading zeros and yes as specified.
- Reject implicit empty values, duplicate decoded keys, non-string keys, forbidden YAML features, invalid UTF-8, multiple documents, inputs over 1 MiB or depth 64.

## Notes

Astra owns the locked tests in `test/yaml_subset_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
