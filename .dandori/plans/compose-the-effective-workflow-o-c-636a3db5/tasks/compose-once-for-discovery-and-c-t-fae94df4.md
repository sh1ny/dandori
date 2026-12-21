---
format: 3
id: "t-fae94df457b60628ad05dea36b248798"
kind: "task"
status: "done"
summary: "Compose once for discovery and compilation in CLI, setup and CI. Test unknown types, companions, setup isolation, composition counts and ordered pre-commit rereads."
assignee: "sh1ny"
parent: "c-636a3db5a4640e62631a6aa945994393"
depends: []
design: ["c-636a3db5a4640e62631a6aa945994393#context","c-636a3db5a4640e62631a6aa945994393#decisions","c-636a3db5a4640e62631a6aa945994393#interactions","c-636a3db5a4640e62631a6aa945994393#state","c-636a3db5a4640e62631a6aa945994393#limits","c-636a3db5a4640e62631a6aa945994393#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-20T11:38:41Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:04:43Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:10:35Z","reason":"Removed both duplicate layering copies from setup.dart, shared loadDiskWorkflow across CLI and CI preflight, and ordered pre-commit rereads by referencedResourcePaths without recomposing; CI run 50622907768 passed on all platforms."}
complexity: "involved"
seal: {"metadata":"381026e9f12381783954d27af9239f1fc08bf8347fe5a118a7445ce650b80ffb","structure":"3abe7d953f2d46c09ba5d765e73636b4f6d0f61ce6d0e9592f24108f49fdb737","Triage":"915b6a010ac5341ef9d25164d02e3ad01b57f53babf4163fb679aef3eeaca83f","Design detail":"82bf706bf2487a7a5361d5eec458413f4b0b97a2d3fc4c31f2587a51a99142be","Work":"c0a14a8813fdb2453daea3e868f271b458822ca42664d723688a74f008703394","Acceptance":"ee7cabe25848c805275b13c05ee8c719acff351f3b942c3c49ad76a9c7060ffa","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Compose once for discovery and compilation in CLI, setup and CI. Test unknown types, companions, setup isolation, composition counts and ordered pre-commit rereads.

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

Compose once for discovery and compilation in CLI, setup and CI. Test unknown types, companions, setup isolation, composition counts and ordered pre-commit rereads.

## Acceptance

- The bundled base, replacement workflow and project patch each compose with ordered explicit patches. Later operations see earlier edits. Policy names and raw-byte hashes match the actual layers in order in both compilation modes; normal compilation retains last-operation diagnostics.
- A configured CLI load, setup load or CI preflight composes once, not once per consumer. Discovery and compilation agree on final layer-relative skills and companions. Existing bad pins and unsafe paths still fail before installation, and setup starts no plugin.
- Invalid project types fail at composition with the source and line, including during discovery. CLI and setup report workflow.invalid and exit 1; CI launches no suites. A valid workflow with no disk skills remains usable.
- With a project disk skill declaring zeta.json before alpha.json, an unchanged CLI write commits without reapplying patches. Both passes use alpha.json, zeta.json, then SKILL.md under that skill's directory. Changing or removing either companion before commit refuses the write with workflow.configuration_changed and leaves the store unchanged.
- A project appearing or disappearing, changed patch bytes, or a changed or removed referenced SKILL.md before commit likewise refuses the write with workflow.configuration_changed.

## Notes

None.
