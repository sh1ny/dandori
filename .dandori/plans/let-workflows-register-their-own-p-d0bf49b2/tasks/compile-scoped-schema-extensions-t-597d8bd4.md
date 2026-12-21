---
format: 2
id: "t-597d8bd41a89cbce2b026e50c10fee29"
kind: "task"
status: "open"
summary: "Compile scoped schema extensions"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-4c32e7b7baba92e4c801873782a984a7"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:03Z"}
complexity: "complex"
seal: {"metadata":"d8965d16515525d9134c5abab40668df60ec2b0a2d799cff21099e9b0541ee3b","structure":"f1894a81d90cde4c3a79987082d281eb8432bc9b5501c865a58b2b0dd5016434","Triage":"833cc8032b71bcdc1fb1409e2bd7fb0f75e2e8eb96bdec43655ce5daef5ad735","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"54401374100e094f2904be1262dc0b3fbf06e785fa20c755a121ef4520888b00","Acceptance":"bb3d89fcd9381f0cb42919d8e863f0a9a72c7a89c364cbe942f2b4ec0dbbb6fa","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Compile scoped schema extensions

## Triage

components: yes | lib/src/workflow_loader.dart:1045 | Give each scope and key one decoder. Resolve cross references after collecting definitions. Check patches against the same declarations.
state: yes | lib/src/workflow_loader.dart:1045 | Keep compiled bindings isolated across projects.
concurrency: no | lib/src/workflow_loader.dart:1045 | Read one immutable view without starting another writer.
boundary: yes | lib/src/workflow_loader.dart:1045 | The editorial desk setting survives a valid patch. Wrong types, extra keys, duplicate owners and missing references give located failures.
volume: no | lib/src/workflow_loader.dart:1045 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/workflow_loader.dart:1045 | A wrong binding can run another workflow rule.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Give each scope and key one decoder. Resolve cross references after collecting definitions. Check patches against the same declarations.

## Acceptance

- The editorial desk setting survives a valid patch. Wrong types, extra keys, duplicate owners and missing references give located failures.

## Notes

None.
