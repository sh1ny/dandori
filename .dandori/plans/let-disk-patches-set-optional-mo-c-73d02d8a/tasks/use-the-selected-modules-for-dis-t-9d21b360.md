---
format: 3
id: "t-9d21b360c23e6464c20234bef770e53f"
kind: "task"
status: "done"
summary: "Use the selected modules for disk patches in CLI, setup and CI. Meet every Acceptance bullet, including all six scopes, refusals, compatibility and the test matrix in Design#verification."
assignee: "sh1ny"
parent: "c-73d02d8a94adcfb79d2c2182e3495ad5"
depends: []
design: ["c-73d02d8a94adcfb79d2c2182e3495ad5#context","c-73d02d8a94adcfb79d2c2182e3495ad5#decisions","c-73d02d8a94adcfb79d2c2182e3495ad5#interactions","c-73d02d8a94adcfb79d2c2182e3495ad5#state","c-73d02d8a94adcfb79d2c2182e3495ad5#limits","c-73d02d8a94adcfb79d2c2182e3495ad5#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-22T16:04:26Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T16:25:34Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T17:02:52Z","reason":"Added composeDiskWorkflow in lib/src/setup.dart and wired it as default in loadDiskWorkflow, runSetupCommand, runCli, and loadCiWorkflow (c985d11); cherry-picked extra binding tests (74e9463). Local: disk_module_settings_test 34/34, workflow_composition_binding_test 10/10, seam_binding_test 2/2, disk_workflow_test 20/20, seam_scoped_schema_test 49/49, effective_workflow_test 9/9, seam_selection_test 13/13; dart format/analyze clean; manual roundLimit=2 check and setup dry-run exit 0; CI run 51111353634 green on Ubuntu, Windows, macOS."}
complexity: "involved"
seal: {"metadata":"5fc66a4b7325ba7e328f286b703f64db8f25965400e7f509695ae7e18f8760bb","structure":"cb5300e6575b04a9ca10e9360e01660c3b7c18ecdcf31ec98c52ec1e9c5fdeab","Triage":"35be2df931beb9ed883b31c714f9a7edca1bcfd3665d8ca38d94e2f463f5b1ac","Design detail":"8aceba15a262576b643364413dd1eedfae3f8a96ef822f3ef842a63e19ecb583","Work":"d6a8420d462019ddb7374212c3d578367d72953e2630c8db26e1053ae495e91b","Acceptance":"26e748cd77e7e55cea5ea54ecf156f4d1b010820965e1bf21f28b6f75c6cea3e","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Use the selected modules for disk patches in CLI, setup and CI. Meet every Acceptance bullet, including all six scopes, refusals, compatibility and the test matrix in Design#verification.

## Triage

components: yes | lib/src/setup.dart:254 | CLI, setup and CI supply defaults separately and must match the Dart loader.
state: no | lib/src/configuration.dart:150 | No stored data or digest format changes.
concurrency: no | lib/src/cli.dart:269 | Fresh reads and commit checks stay in place.
boundary: no | lib/src/setup.dart:516 | Same local files, grants and installed modules. No new input or public API.
volume: no | lib/src/configuration.dart:130 | Reuse the bounded index builder once per disk composition.
harm: no | lib/src/setup.dart:525 | Validation still precedes publication. No new write or authority.

## Design detail

context: c-73d02d8a94adcfb79d2c2182e3495ad5#context
decisions: c-73d02d8a94adcfb79d2c2182e3495ad5#decisions
interactions: c-73d02d8a94adcfb79d2c2182e3495ad5#interactions
state: c-73d02d8a94adcfb79d2c2182e3495ad5#state
limits: c-73d02d8a94adcfb79d2c2182e3495ad5#limits
verification: c-73d02d8a94adcfb79d2c2182e3495ad5#verification

## Work

Use the selected modules for disk patches in CLI, setup and CI. Meet every Acceptance bullet, including all six scopes, refusals, compatibility and the test matrix in Design#verification.

## Acceptance

- The sole task covers all Design blocks. CLI check, prime, setup and CI preflight always use one internal default for disk composition. Preserve callback injection and bare custom composition. Leave configuration.dart unchanged. Respect omitted and empty selections, apply project then explicit layers once in order, and preserve discovery, offline setup and fresh reads.
- Through both check and setup, disk patches set the same values as loadWorkflow at workflow, kind, format, section, step and transition scope. Verify the exact roundLimit 2 patch, an empty selection refusing a missing setting and an explicit override of a project patch. A project patch works in prime and CI preflight. Run the matrix and suites in Design#verification.
- Unknown and wrong-typed settings still fail with exit 1, workflow.invalid and the offending path. A correctly typed value that still fails validation exposes the module or later compiler error instead of a missing scalar, including cycles.invalid_round_limit for zero on plan-v3-review. Keep the refusal classes in Design#state.
- Even without patches, invalid module selection can now precede another error. With an unreadable skill file this can change exit 3 store.io to exit 1 workflow.invalid. Valid selection with that file still exits 3. Preserve other exit conventions, unpatched valid results, events, digests, replay, JSON keys, patch syntax and Dart acceptance.
- Keep the engine and patcher generic. No default names or copied settings in core, new API, user options or changes outside Design#limits. Check overlap and size against Design#overlap and Design#size before shipping.

## Notes

None.
