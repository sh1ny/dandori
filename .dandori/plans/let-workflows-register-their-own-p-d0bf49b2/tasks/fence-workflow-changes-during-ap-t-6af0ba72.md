---
format: 2
id: "t-6af0ba7248ced416ecc1538a3aa16de8"
kind: "task"
status: "done"
summary: "Fence workflow changes during approval"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:12Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:24:26Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:24:49Z","reason":"Guarded commit rereads base selection and patch bytes before publication and refuses workflow.configuration_changed without writing; CI run 50943215000 passed and seam_guard_test passes."}
complexity: "involved"
seal: {"metadata":"0948b4065c749136a5ae3e1352e2b316c38d41195c3a41c54960fd6c933d1b64","structure":"9f4ee5782b4fc47ae7fa444a474bc890fba6acf091f042cf49a39ae0b41a35ec","Triage":"f1bfee521c5faeaf760a999cd386243c16bc788b1d10f691d83dffce3ec7ea3f","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"7f98ed1b350f81f5afb5886c16796e1c5e1bf73253c8abe9e3e870526d0780f7","Acceptance":"caf90363c31ccc5a07ce4b7a1b1650c7a8e0eb05140114a55eb9e065e700b6b7","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Fence workflow changes during approval

## Triage

components: yes | lib/src/guarded_commit.dart:235 | Reuse source rereads and snapshot checks. Keep registration state immutable and keep provider work outside the project lock.
state: yes | lib/src/guarded_commit.dart:235 | Keep compiled bindings isolated across projects.
concurrency: yes | lib/src/guarded_commit.dart:235 | Interleaved callers must not share mutable configuration.
boundary: yes | lib/src/guarded_commit.dart:235 | Changing selection or a patch while the prompt is open refuses publication and leaves the history unchanged.
volume: no | lib/src/guarded_commit.dart:235 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/guarded_commit.dart:235 | A wrong binding can run another workflow rule.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Reuse source rereads and snapshot checks. Keep registration state immutable and keep provider work outside the project lock.

## Acceptance

- Changing selection or a patch while the prompt is open refuses publication and leaves the history unchanged.

## Notes

None.
