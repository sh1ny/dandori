---
format: 2
id: "t-597d8bd41a89cbce2b026e50c10fee29"
kind: "task"
status: "active"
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
complexity: "complex"
seal: {"metadata":"cea8ca2b0d663f7c55b270ca8ae0972d8343dde7bb8c3ca317498c509cc9af03","structure":"f1894a81d90cde4c3a79987082d281eb8432bc9b5501c865a58b2b0dd5016434","Triage":"833cc8032b71bcdc1fb1409e2bd7fb0f75e2e8eb96bdec43655ce5daef5ad735","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"54401374100e094f2904be1262dc0b3fbf06e785fa20c755a121ef4520888b00","Acceptance":"a89e6b416da504a924d187f917f7eedf53111f1fe415c39435739179640a58ee","Notes":"0e5389dfc646f0a6aa8d9a3c1a3d77fa4c0e6f15a0a1358d3da309cbffdc66d2"}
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

PR #19 review 6451280379 supersedes the staged-refusal criterion. This task stays open until the PR gate. By merge, implement every registration type used by a selected module or refuse it at load, naming the module and unsupported registration. No registration may load silently unused.
