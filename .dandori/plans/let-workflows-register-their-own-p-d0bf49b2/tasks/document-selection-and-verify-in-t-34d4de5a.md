---
format: 2
id: "t-34d4de5a58d54be20403a2ff27b9b1e0"
kind: "task"
status: "open"
summary: "Document selection and verify integrated parity"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-d6b8e1fd2a4f2f0bdafb39947c472f48","t-990d2dbed89c4c89635f2038cd38029f"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:52Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:54:13Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:05Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:06:06Z","section":"Acceptance"}
complexity: "involved"
seal: {"metadata":"4136d9a2b464b6ea4f48fb867b32b3022bc0d5866f6677c09709fb135e9066ee","structure":"96f55d751d0a41851eb9c0f96ef4011137539f63fba0a3d7350171972996ec2a","Triage":"f7130f07d3dc4fcd54f729b6c9b301f0ff22091ba34e30200cbe0fb0c75fac6a","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"65a93c3cc32c272004ff9160800e309e16f3b7c50527ef258a56efd3ba133f35","Acceptance":"3fc918cc292d6871d52b9539a6cb7f8ddb444ba8673135f5e17e017b4106614b","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Document selection and verify integrated parity

## Triage

components: yes | lib/src/configuration.dart:290 | Explain trusted installation, legacy omission, explicit selection and diagnostics. Exercise the public editorial example and run the frozen comparison on the final candidate.
state: yes | lib/src/configuration.dart:290 | Reuse the selected graph without changing it.
concurrency: yes | lib/src/configuration.dart:290 | Interleaved callers must not share mutable configuration.
boundary: yes | lib/src/configuration.dart:290 | The public fixture works without internal imports. Capture the integrated and candidate SHAs and zero differences. Run check and report the three-platform CI results.
volume: yes | lib/src/configuration.dart:290 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/configuration.dart:290 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Explain trusted installation, legacy omission, explicit selection and diagnostics. Exercise the public editorial example and run the frozen comparison on the final candidate.

## Acceptance

- The public fixture works without internal imports. Capture the integrated and candidate SHAs and zero differences. Run check and report the three-platform CI results.
- Complete t-f08d348d1ebdae6c67ac38fdafe73b0b and t-7a910d582707fc4346cbd0b34d8a2710 before integrated verification. Include the resource guard and verdict fold results in the handoff.
- PR gate: Core has no branch on module id. The default workflow's checks, read steps and shapes live in the shipped module and merge like any other module; no private default tables remain in core.
- PR gate: By merge, implement every registration type used by a selected module or refuse it at load, naming the module and unsupported registration. No registration may load silently unused.
- The frozen graph view is built once per GraphSnapshot and reused by every module check and read step; a test counts builds (no timing limits).

## Notes

None.
