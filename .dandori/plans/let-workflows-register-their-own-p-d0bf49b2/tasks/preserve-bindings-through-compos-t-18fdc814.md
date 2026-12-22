---
format: 2
id: "t-18fdc814ed97385ef35772f008bfbba0"
kind: "task"
status: "done"
summary: "Preserve bindings through composition"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-597d8bd41a89cbce2b026e50c10fee29","t-b2cfb6618d8968b53b0ece4f41381030"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:09Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:21Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:23:49Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:24:20Z","reason":"Neutral configuration types split into lib/src/core/configuration_types.dart, workflow extensions and roles preserved across skill resolution and withReadCommands, prime rules and engine prime dispatch wired; CI run 50943215000 passed and seam_binding_test passes."}
complexity: "complex"
seal: {"metadata":"b69b4073cf40497ac286cd5411db88dac9a948322536e5f3acd76f579eaf4c6f","structure":"cc9aef88c40b8e86230517bcb7f2c0bfe5fa554b915aca7f76c0ad0c24613a8b","Triage":"11f5921a5e5a1b90e65ddcff3287aabcba80c0e5d4c4426f2726b73bb727f4a7","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"ecf524a479139955f403a70bd21114bab7151780d7bf9f5e5cd6c6a49f36c96d","Acceptance":"1f7b3d629872769d28aa8aa570c14eb558c1410b91ac76931b3c14a65f7eca30","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Preserve bindings through composition

## Triage

components: yes | lib/src/skills.dart:243 | Carry the same definitions through setup, synchronous and asynchronous loading, skill resolution, read-command copies, help and public helpers. Split neutral configuration types from host wiring.
state: yes | lib/src/skills.dart:243 | Keep compiled bindings isolated across projects.
concurrency: yes | lib/src/skills.dart:243 | Interleaved callers must not share mutable configuration.
boundary: yes | lib/src/skills.dart:243 | The same custom check works after copies and in graph replay. Setup rejects invalid local declarations without starting a provider.
volume: no | lib/src/skills.dart:243 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/skills.dart:243 | A wrong binding can run another workflow rule.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Carry the same definitions through setup, synchronous and asynchronous loading, skill resolution, read-command copies, help and public helpers. Split neutral configuration types from host wiring.

## Acceptance

- The same custom check works after copies and in graph replay. Setup rejects invalid local declarations without starting a provider.
- Synchronous, asynchronous and setup compilation all reject unsupported selected registrations before any provider starts.

## Notes

None.
