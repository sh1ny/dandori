---
format: 2
id: "t-1b03773a5da8650bc31219e07bd3f261"
kind: "task"
status: "done"
summary: "Compile module fragments on all six definition scopes"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-597d8bd41a89cbce2b026e50c10fee29","t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:38:13Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:38:43Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:46:43Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T02:52:02Z","reason":"Compiled module fragments on all six definition scopes (workflow, kind, format, section, step, transition) with closed-key/type validation, immutable per-scope storage, second-pass validate, explicit depends, and workflowFields/extension compatibility. Verified in test/seam_scoped_schema_test.dart (+49) and test/seam_review_fixes_test.dart (+21). CI green on Windows, Ubuntu and macOS at 8edf9270a91ed4ff548fbeb2d411128bb10902cb: https://github.com/sh1ny/dandori/actions/runs/50956544489"}
complexity: "involved"
seal: {"metadata":"28bbd79406a29b5c8d7b1b5687594a0b5fef787a9f16e1e173c29a8f48c916e9","structure":"27b48441cec68efa5b551fbe20d3e4dbdeaa0f78c713cbcec04d8606c1e773d6","Triage":"86c95d3f60c93685ad4fa6c79a8475f93c345beb98168ea39f3de111559ac107","Design detail":"7d2d10b925f8fb532fa69118f5a0302090f42e0bccfbd3056efce48b0dc98b38","Work":"52f414188a605ea07f73d0cd41f6334d59b753813005b1225b2866b83179d338","Acceptance":"c2b6b6852adef01dd4134010b88db8174fbcf8a4c169df244f9f1382bbbd23c8","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Compile module fragments on all six definition scopes

## Triage

components: yes | lib/src/workflow_loader.dart:1124 | The public declaration, six parser sites and compiled views share one contract.
state: yes | lib/src/workflow_loader.dart:1124 | Keep decoded values on the correct definition across copies.
concurrency: no | lib/src/workflow_loader.dart:1124 | Build each configuration in isolation before resolving providers.
boundary: yes | lib/src/workflow_loader.dart:1124 | Validate untrusted YAML before calling a decoder.
volume: yes | lib/src/workflow_loader.dart:1124 | Index fragment ownership once per configuration.
harm: yes | lib/src/workflow_loader.dart:1124 | A misplaced value could change which transition is valid.

## Design detail

context: The current top-level decoder cannot bind a field on an individual step.
decisions: Use one scope and key index for declarative fragments and the existing workflow input.
interactions: Resolve references after all definitions exist, before live providers or setup actions.
state: Keep values immutable and separate when the same key occurs on several definitions.
limits: Bound decoder input and preserve generic validation and closed keys.
verification: Run the custom module compilation cases for every scope and retain the original editorial tests.

## Work

Extend registration, compilation and typed lookup to nested definitions. Expose the declarations to the patch task. Do not special-case shipped fields.

## Acceptance

- Declare schema fragments by scope and key for workflow, kind, format, section, step and transition. Compile each with one mechanism. Keep workflowFields and extension(moduleId, key) working through it.
- A fragment declares closed child keys, types, required values, patchable leaves and a decoder. Check required and unknown keys and scalar types before decoding. Supply a bounded source node with path and location. Report the rule, source and offending path.
- Store immutable typed results by module, scope and definition identity. The same key on different scopes or siblings cannot overwrite another value. Reject duplicate owners in one scope even when their types agree.
- After all definitions exist, resolve references in a second pass. Allow forward references and reject missing targets before any provider starts. Require explicit module dependencies and fail at load if absent. Never select dependencies implicitly.
- Preserve the core envelope, IDs, graph constraints, reserved event keys, strict YAML bounds, scalar types and source order. A module cannot relax those rules. Run the compilation cases in test/seam_scoped_schema_test.dart.
- Finish this task and t-312e5b3e2a27e015c47c9b64997b5154 before t-7bb777bc starts. Other selected modules can read compiled extension data by module ID and scope, never mutate it.

## Notes

None.
