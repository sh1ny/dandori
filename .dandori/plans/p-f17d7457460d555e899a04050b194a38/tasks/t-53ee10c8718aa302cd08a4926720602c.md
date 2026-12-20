---
format: 2
id: "t-53ee10c8718aa302cd08a4926720602c"
kind: "task"
status: "done"
summary: "Install runnable verdict envelopes and closure guidance"
parent: "s-fcdde74c8b78c6e1a17cb4dd3bebffa3"
depends: []
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#reports","p-f17d7457460d555e899a04050b194a38#selection"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:33:55Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:55:04Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T01:02:01Z","reason":"Landed in 5a3f9e9; 3-OS CI run 50562273509 (https://github.com/sh1ny/dandori/actions/runs/50562273509) green; next record commit will verify test/review_examples_test.dart un-skipped on all 3 OSes."}
complexity: "complex"
seal: {"metadata":"2585a199c33ef5210e75b2e001d4b45ad87224414eee8366912ad8bdddbee90f","structure":"1c4759e08264185b0dbad9d5115b3233c615734a8e114d8346f58fe871a39248","Triage":"917ac447b4c4f43895a8b41fe27a3e6dec5082a1e4bb5a372f4a02a4d192c720","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"811c20931a967d0ff8f698f781fd4b2e4d1c744e51caf0f1627b50e4f8727180","Acceptance":"bbc1f8849c2cf628d504ce43db3b37455483eb187ffa95d2ca02f3f2f9502762","Notes":"4b869391045eeaf4545e3a22b4e7e83651df74003d53b2e7302abcc5f57de6d2"}
---
# Install runnable verdict envelopes and closure guidance

## Triage

components: yes | lib/src/skills.dart:67 | Packaging and setup must deliver both examples.
state: yes | lib/src/skills.dart:67 | Installed content pins change.
concurrency: yes | lib/src/skills.dart:67 | Protect interrupted installations.
boundary: yes | lib/src/skills.dart:67 | Reviewers submit external JSON.
volume: no | lib/src/skills.dart:67 | Two small examples.
harm: yes | lib/src/skills.dart:67 | Wrong examples can misdirect a verdict.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Ship pass-code.json and request-code.json alongside SKILL.md in dandori-code-review, link them from the skill and install with content integrity and safe upgrade handling. Repin changed skills and regenerate the bundle. Update closure guidance to require inspecting actual selection and a fresh run if any unit suite was skipped.

## Acceptance

- CI loads only installed JSON files, substitutes fixture identities and coordinates and records a pass and a blocking request in separate stores. No prose parsing or model tests.
- Keep existing reviewer rules. Reject changed example bytes during installation; retain normal collision protection. Verify all modified pins and bundle.

## Notes

Astra baseline: test/review_examples_test.dart. Activate reviewed planner input only after green bootstrap CI, in this story’s lock commit. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
