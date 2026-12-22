---
format: 2
id: "t-990d2dbed89c4c89635f2038cd38029f"
kind: "task"
status: "done"
summary: "Keep core independent of host defaults"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-6af0ba7248ced416ecc1538a3aa16de8","t-22f61cdbda41c16de0ace2e7db65ece8","t-f04138276edd84940bd4738e3a626911","t-ae6e49dcae72662ecd83656bf071756d","t-cf80709fdabfeadf014debda9c5dae62"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:48Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:27:51Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:27:54Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:58:29Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:42:39Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:12:08Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:24:26Z","reason":"Commit c04d15f: core execution independent of host defaults and defaultCheckRegistry, PR review clean, CI 51019562267 green on all three OSes."}
complexity: "complex"
seal: {"metadata":"a1da355e5694efeb8c39a4c53cc9dbbb2cd1b952cd03746ffa6d21be24963a6c","structure":"b3ff799f730aa9395d8914f08578d34c75b7dbc1a914d0548ad67ec70f7cf593","Triage":"7d148b29393dbd1a272a5bb03fc9d9a1d8118a9ad8ac6429818ac32e3e11e670","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"ab091636b4128762e5e91f1bcb0d53daecbb84995743e4fa0d82a4d7132bac50","Acceptance":"4e0ec005daab832bc0a010716d72dd77d7539c4b01580b61c851092e65566923","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep core independent of host defaults

## Triage

components: yes | lib/src/engine.dart:322 | Finish host binding and remove registry fallbacks. Separate generic execution libraries from legacy entry points. Resolve imports, exports, parts and conditional paths in the shipped library guard.
state: yes | lib/src/engine.dart:322 | Reuse the selected graph without changing it.
concurrency: no | lib/src/engine.dart:322 | Read one immutable view without starting another writer.
boundary: yes | lib/src/engine.dart:322 | Every execution root resolves and none can reach host or shipped module code, including indirectly. Compatibility callers still load their v1 workflows.
volume: yes | lib/src/engine.dart:322 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/engine.dart:322 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Remove default registry fallbacks in execution and replay. Bind the legacy profile at host entry points and split neutral inputs from configuration and model exports. Keep the final dependency audit and remaining host resource edges in the dependent guard task.

## Acceptance

- Direct v1 callers still get the historical profile from host adapters. Explicit empty selection cannot inherit a handler through the engine, codec, graph or replay.
- Execution and replay import neutral contracts, not the public entry point, configuration host or shipped review implementation.
- No core path falls back to defaultCheckRegistry. Both structuralValid and inspectRecordIntegrity use the runner’s registry. A workflow combining structuralValid with a custom module check passes.
- Keep the compatibility profile, default catalog and cached default workflow in lib/src/default_workflow.dart. Public library, CLI and configuration host use that helper. The helper imports shipped code and generic compiler. Never import the host from a module or expose a model export back to the host.
- Keep const MarkdownCodec, legacy Workflow inputs, defaultWorkflow and defaultCheckRegistry.validateWorkflow at existing host paths. Use neutral implementations internally. No service locator, lazy global fallback or duplicate compiler or registry. Reject mismatched registries. Verify default and configured paths separately.
- Run protected direct-constructor and enum fixtures custom_workflow_test.dart and review_renamed_field_test.dart through the same bindings as YAML without changing those tests.

## Notes

None.
