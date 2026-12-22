---
format: 2
id: "t-4c32e7b7baba92e4c801873782a984a7"
kind: "task"
status: "done"
summary: "Select installed modules by ID"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: []
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:08:59Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T22:45:32Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T00:47:19Z","reason":"CI run 50936688600 passed on ubuntu-latest, macos-latest, and windows-latest for 6de2b9f; seam_selection_test passes."}
complexity: "involved"
seal: {"metadata":"a1d1800b4a56a19b6534770716c9afd537fa7d289712e089ab8e00dc2fce828b","structure":"88e9c802b25a9bff09c1cee2344d5f9be2c03e15be93878c8dae72e1cabf783c","Triage":"a2d3e6e8f1aa1e783d495193be13cbd176706614269113847cb3ddbc4c298e1f","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"1951b7c32705743ec765e347443b1a3127951f94185437aa088727a74231ba4e","Acceptance":"0c4a5179e1a6caa44f825d109738a84cc4bed5f9975deeed82dcaa1a7b3c441a","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Select installed modules by ID

## Triage

components: yes | lib/src/configuration.dart:94 | Resolve the immutable host catalog before patching. Distinguish omitted, empty and explicit sets. Never load project code.
state: yes | lib/src/configuration.dart:94 | Keep compiled bindings isolated across projects.
concurrency: no | lib/src/configuration.dart:94 | Read one immutable view without starting another writer.
boundary: yes | lib/src/configuration.dart:94 | Unknown and repeated IDs or an attempted selection patch fail before provider calls. An empty selection accepts only core names.
volume: no | lib/src/configuration.dart:94 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/configuration.dart:94 | A wrong binding can run another workflow rule.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Resolve the immutable host catalog before patching. Distinguish omitted, empty and explicit sets. Never load project code.

## Acceptance

- Unknown and repeated IDs or an attempted selection patch fail before provider calls. An empty selection accepts only core names.

## Notes

None.
