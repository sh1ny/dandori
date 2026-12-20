---
format: 3
id: "t-f571615b5525504e5f0b82c16ea28078"
kind: "task"
status: "done"
summary: "Extract composition behind loadWorkflow without changing its public contract. Test base selection, layer order, directory origins, policy hashes and located errors."
assignee: "sh1ny"
parent: "c-636a3db5a4640e62631a6aa945994393"
depends: []
design: ["c-636a3db5a4640e62631a6aa945994393#context","c-636a3db5a4640e62631a6aa945994393#decisions","c-636a3db5a4640e62631a6aa945994393#interactions","c-636a3db5a4640e62631a6aa945994393#state","c-636a3db5a4640e62631a6aa945994393#limits","c-636a3db5a4640e62631a6aa945994393#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-20T11:38:41Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T11:54:15Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:03:45Z","reason":"Extracted composeEffectiveWorkflow and loadComposedWorkflow behind loadWorkflow without changing public API; CI run 50621895908 passed on all platforms."}
complexity: "involved"
seal: {"metadata":"d0383c6dddfefba212d0d1c7b25bfb036965a2fad31230a85688a9b4c60ca1e3","structure":"defe02efc4c32a9d3d649bb571be31e905ba2931942534d88040c0ddbf61422d","Triage":"915b6a010ac5341ef9d25164d02e3ad01b57f53babf4163fb679aef3eeaca83f","Design detail":"82bf706bf2487a7a5361d5eec458413f4b0b97a2d3fc4c31f2587a51a99142be","Work":"0c4eb544c692117902d516d172ce4bdb050e4854318b39eb8ab0f9ffc1b02bba","Acceptance":"ee7cabe25848c805275b13c05ee8c719acff351f3b942c3c49ad76a9c7060ffa","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Extract composition behind loadWorkflow without changing its public contract. Test base selection, layer order, directory origins, policy hashes and located errors.

## Triage

components: yes | lib/src/cli.dart:207 | Configuration, disk discovery, setup and CI must agree on one interpretation and on the new discovery error.
state: no | lib/src/configuration.dart:201 | The result lives only for this load. No stored format, receipt or digest contract changes.
concurrency: no | lib/src/engine.dart:4768 | Keep the existing fresh pre-commit check and lock order. No shared cache or new writer.
boundary: no | lib/src/setup.dart:283 | Reuse existing YAML, disk, pin and provider checks. No new input, grant, file access or public interface.
volume: no | tool/test_target.dart:353 | The same bounded inputs are processed fewer times.
harm: no | lib/src/setup.dart:294 | Bad types already stop compilation before publication. Discovery now refuses earlier; no new destructive operation or authority.

## Design detail

context: c-636a3db5a4640e62631a6aa945994393#context
decisions: c-636a3db5a4640e62631a6aa945994393#decisions
interactions: c-636a3db5a4640e62631a6aa945994393#interactions
state: c-636a3db5a4640e62631a6aa945994393#state
limits: c-636a3db5a4640e62631a6aa945994393#limits
verification: c-636a3db5a4640e62631a6aa945994393#verification

## Work

Extract composition behind loadWorkflow without changing its public contract. Test base selection, layer order, directory origins, policy hashes and located errors.

## Acceptance

- The bundled base, replacement workflow and project patch each compose with ordered explicit patches. Later operations see earlier edits. Policy names and raw-byte hashes match the actual layers in order in both compilation modes; normal compilation retains last-operation diagnostics.
- A configured CLI load, setup load or CI preflight composes once, not once per consumer. Discovery and compilation agree on final layer-relative skills and companions. Existing bad pins and unsafe paths still fail before installation, and setup starts no plugin.
- Invalid project types fail at composition with the source and line, including during discovery. CLI and setup report workflow.invalid and exit 1; CI launches no suites. A valid workflow with no disk skills remains usable.
- With a project disk skill declaring zeta.json before alpha.json, an unchanged CLI write commits without reapplying patches. Both passes use alpha.json, zeta.json, then SKILL.md under that skill's directory. Changing or removing either companion before commit refuses the write with workflow.configuration_changed and leaves the store unchanged.
- A project appearing or disappearing, changed patch bytes, or a changed or removed referenced SKILL.md before commit likewise refuses the write with workflow.configuration_changed.

## Notes

None.
