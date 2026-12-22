---
format: 2
id: "t-597d8bd41a89cbce2b026e50c10fee29"
kind: "task"
status: "done"
summary: "Compile scoped schema extensions"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-4c32e7b7baba92e4c801873782a984a7"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:03Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:24Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:19Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T00:55:51Z"}
  - {"action":"edit","to":"active","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:06:05Z","section":"Notes"}
  - {"action":"edit","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:22:18Z","section":"Notes"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:23:43Z","reason":"CI run 50943215000 passed on ubuntu-latest, macos-latest, and windows-latest for 6ce12a6. Scoped workflow schema extensions and show/next descriptions are built; the rule that every registration type a selected module uses is implemented or refused at load is enforced by t-34d4de5a and plan Notes. Still unwired: section validators (t-1bc3506a), waiting and prime descriptions (t-ae6e49dc), and moving the default independent-review prime rule (t-cf80709f)."}
complexity: "complex"
seal: {"metadata":"cfbead415673442c2584a2b8e5157b726a1a078990028cd2758fd349812635f7","structure":"f1894a81d90cde4c3a79987082d281eb8432bc9b5501c865a58b2b0dd5016434","Triage":"833cc8032b71bcdc1fb1409e2bd7fb0f75e2e8eb96bdec43655ce5daef5ad735","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"54401374100e094f2904be1262dc0b3fbf06e785fa20c755a121ef4520888b00","Acceptance":"a89e6b416da504a924d187f917f7eedf53111f1fe415c39435739179640a58ee","Notes":"49cecdf0a5b1b2bad83e44a3bb1ccacec688a6aea578d031b16a891076bc1820"}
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
- Schema decoders return a located Diagnostic for invalid values rather than throwing a rule string. Preserve rule, field and source through patch compilation.
- Until a registration type is implemented, the loader refuses any selected module that supplies it. Identify the module and unsupported registration at load rather than ignoring it or treating a custom shape as prose.

## Notes

PR #19 review 6451280379 supersedes the staged-refusal criterion. This task closes with scoped workflow schema extensions and show/next descriptions built. The rule that every registration type a selected module uses is implemented or refused at load, with none silently unused, is enforced by t-34d4de5a and the plan Notes. Still unwired at closure: section validators (t-1bc3506a), waiting and prime descriptions (t-ae6e49dc), and moving the default independent-review prime rule (t-cf80709f).
