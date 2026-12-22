---
format: 1
id: "c-73d02d8a94adcfb79d2c2182e3495ad5"
kind: "change"
status: "review"
summary: "Let disk patches set optional module settings"
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T15:15:59Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T15:16:05Z","policy":{"level":"medium","rank":2,"sources":["trigger:components=yes(medium)","work:involved(medium)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"7164f1a67a8721d1e5f7bdd1eb32dc8c75e1a0cff2b862b7bff852867222e4cb"}]}},"cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"4ac0e8ecaadeb4395cf520db9cd7862976e9f9bedd726ccc3468e01feae1ca6e","structure":"db7bfc4429f89661da33777921afeeaae7dbec17b999ffcd321f4bbdd943368a","Scenario":"154161f9818ea535384e02997c64c2888dbabc734095d1448b67b396a8f3870c","Risk":"d248eb865cc3cd208f55b7aa108801e0129b80f88c1a4ad401acebeb540141d4","Work":"0057da0a160968b8b9a8652d0d83d1d06325cff94331ebf5601feb4d310a7adb","Design":"2bb71814743dd52028c77344a8b1d8a6fc295db28326184895d20ed332de66a4","Acceptance":"8bf96b4710104939cbc4a882f8305937de20dcf4f3df078ad2e370cdd576c5b1","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"6db60c55004616cae1c789826e2e549bea246e17fbef50309bfadd4a34956b79"}
---
# Let disk patches set optional module settings

## Scenario

A maintainer sets steps[id=plan-v3-review].roundLimit to 2 with a schema 1 set operation. At 05d5e42 both --patch FILE check and --patch FILE setup --agent codex --dry-run exit 1 with workflow.invalid at operation 0. They say the scalar does not exist. The step has a cycle and the cycles module declares this optional integer. The same patch belongs in the workflow that loadWorkflow accepts.

## Risk

Users: Project maintainers and CLI callers who patch a workflow, install skills or select CI suites.
Threats: Disk loads reject a valid setting, accept an unknown or mistyped setting, or disagree with the Dart loader.
Scale: One selected fragment index per patched composition within the existing YAML limits.
Good enough: Both disk paths follow the selected modules at all six scopes. Invalid settings still fail before use.

## Work

- involved | Use the selected modules for disk patches in CLI, setup and CI. Meet every Acceptance bullet, including all six scopes, refusals, compatibility and the test matrix in Design#verification.

## Design

### [triage] Medium risk

components: yes | lib/src/setup.dart:254 | CLI, setup and CI supply defaults separately and must match the Dart loader.
state: no | lib/src/configuration.dart:150 | No stored data or digest format changes.
concurrency: no | lib/src/cli.dart:269 | Fresh reads and commit checks stay in place.
boundary: no | lib/src/setup.dart:516 | Same local files, grants and installed modules. No new input or public API.
volume: no | lib/src/configuration.dart:130 | Reuse the bounded index builder once per patched load.
harm: no | lib/src/setup.dart:525 | Validation still precedes publication. No new write or authority.

### [context] Why disk loads differ

At 05d5e42 the WorkflowComposer callback has no modules parameter. When omitted, configuration.dart:123-138 checks selection syntax but supplies an empty fragment index to applyPatchLayers, its only production call. workflow_patches.dart:400 then treats an absent optional field as a missing ordinary scalar. Compilation gets the catalog too late. In contrast, loadWorkflow passes even an empty list of extra modules, so composition selects from the shipped catalog plus extras before patching.

### [decisions] Bind the host once

Use one internal disk composer in lib/src/setup.dart as the default in all four places below. Forward the same inputs to composeEffectiveWorkflow. In configuration.dart let that adapter request shipped selection only when patchNodes is nonempty, after parsing. Reuse the modules != null branch with zero extra modules. Do not pass the shipped list twice. Keep unpatched loads on their current path. A project may itself be a patch, so do not decide from explicit patches alone. Keep this choice private to the host, not a user flag.

### [modules] Caller inventory

- lib/src/cli.dart:55 supplies runCli's default. Ordinary commands at 296 and prime at 1154 use loadDiskWorkflow. Setup at 257 forwards the same callback to runSetupCommand. Uninstall and preference changes need no composition.
- lib/src/setup.dart:248,254 defaults and invokes the disk loader's callback before skill discovery and loadComposedWorkflow. At 294,505 setup has its own default and composes before discovery and compileWorkflowNodeForSetup, without live providers.
- tool/test_target.dart:305 supplies loadCiWorkflow's default for project preflight before suite selection. It forwards to loadDiskWorkflow. Keep callback injection for existing callers.
- lib/src/configuration.dart:289,294 already binds loadWorkflow for both stages. tool/compare_workflow_replay.dart:639 uses it unpatched. lib/src/default_workflow.dart:20 compiles the bundled node directly with shipped modules. No other production patch entry. The CLI reread compares bytes only.
- Keep bare composition available for custom hosts that bind later. The locked test/seam_binding_test.dart:11,49 composes a press workflow before supplying its catalog to the compiler. Globally defaulting extras to an empty list would reject it.

### [interactions] Apply once

Resolve the base selection before applying project then explicit patches. Omission uses the v1 selection, an explicit empty list selects none. Preserve discovery order, source names, hashes, rereads and offline setup. Leave loadWorkflow and generic patch and graph rules alone. No default names or copied settings in core.

### [state] Compatibility and diagnostics

Keep default behavior without patches, stored events, digests, replay, check results, JSON keys, exit conventions and patch syntax. A valid missing leaf now succeeds instead of workflow.invalid. Invalid patches still exit 1 with workflow.invalid and a path. Inside the reason, an unknown reviewCycles entry field changes from missing scalar to modules.unknown_field. A wrong scalar type changes from missing scalar or generic type mismatch to modules.type. Disallowed fragment operations or shapes can change from generic patch or compile errors to modules.immutable. Unowned missing leaves keep the generic refusal. On a patched base with invalid module selection, selection errors can now precede patch, discovery or compilation errors and lack the later compilation wrapper. No other output changes intended.

### [limits] Scope

No new operations, path grammar for hyphenated map IDs, better locations, public module API, configuration, cache, flags or seam part II work. Malicious modules, forged records and hand-edited stores are outside this change.

### [verification] One task, both hosts

Use unlocked test/workflow_composition_binding_test.dart. The disk workflow suite is locked. Run a table through runCli check and setup --agent codex --dry-run with actual files and the default composer. Use the exact step patch above. In the publishing fixture supply an existing cycle entry missing rounds and a transition missing verdictRole. No shipped fragment covers kind, format or section. For each, add a test-only optional integer fragment to the installed cycles module in an isolated Dart isolate. Exercise both hosts without changing production APIs or sharing changes with other tests. Compare valid cases with loadWorkflow. Check unknown and wrong-type refusals by code and path, never prose. Include a project patch through prime and CI preflight. Use temporary roots with cleanup, no sleeps or timing assertions. Run the targeted binding, disk workflow, seam binding and scoped schema suites. Full suite only on CI.

### [overlap] Merge order

At bd52239 PR 24 plans discovery, prime, engine and shipped_modules.dart changes. It does not change this host binding. At ec23113 PR 21 plans module and loader work and a configuration.dart recheck. Neither branch has product edits yet. No shared production hunk expected. If configuration.dart changes on both sides, preserve disk selection and rerun the six scopes after rebasing. Part II builds second and must check its moved declarations through both hosts. The later merger resolves records first, runs mise run cli -- reindex, stages the generated .dandori/INDEX.md and runs mise run cli -- check. Never merge index text by hand.

### [size] One PR

One task in one group. One existing capability changes, workflow patch loading. No new capabilities or spec files. Four default sites and one adapter, about 30 to 50 changed code lines, 2 KB. One table and fixtures, about 150 test lines, 6 KB. No generated code. Allow 30 KB for records and index through closure. About 38 KB total and 25,000 review tokens including nearby source. Report growth of half again before continuing.

## Acceptance

- The sole task covers all Design blocks. CLI check, prime, setup and CI preflight use one internal default for disk composition. Resolve the base selection once for patching, including omitted and empty selections, then apply project and explicit layers once in order. Preserve callback injection, bare custom composition, discovery, offline setup and fresh reads.
- Through both check and setup, disk patches set absent optional settings at workflow, kind, format, section, step and transition scope just as loadWorkflow does. The exact roundLimit 2 patch succeeds. A project patch works in prime and CI preflight. Run the fixture matrix and targeted suites in Design#verification.
- Unknown and wrong-typed settings still fail before use with exit 1, workflow.invalid and the offending path. Keep the error differences within Design#state. Do not change unpatched defaults, events, digests, replay, other check results, JSON keys, exit conventions, patch format or Dart acceptance.
- Keep the engine and patcher generic. No default names or copied settings in core, new API, options visible to users or changes outside Design#limits. Check overlap and size against Design#overlap and Design#size before shipping.

## Open questions

None.

## Notes

Owner item 609. Independent plan review before owner acceptance. Lock the formatted regression tests to the generated task after acceptance.
