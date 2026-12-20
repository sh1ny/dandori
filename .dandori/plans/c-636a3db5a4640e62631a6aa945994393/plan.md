---
format: 1
id: "c-636a3db5a4640e62631a6aa945994393"
kind: "change"
status: "review"
summary: "Share one workflow composition across loading, skill discovery, setup and CI; reject unknown project types at discovery."
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:20:49Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:21:11Z","policy":{"level":"medium","rank":2,"sources":["trigger:components=yes(medium)","work:involved(medium)","work:involved(medium)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"dc85c6053ecb79ee7443361b8da2df3e0bd2fc8af5c8d8b62e6f985159901bfb"}]}}}
seal: {"metadata":"7f211ba726e81f73e5ac9bb2ae6d5d9860917e3babb7c15ac5cfbe39d55dcdcd","structure":"8f4d492a7efeeef14df6bd63a181e2e8ad6b84257ac0807e1ea489e62a92f2d1","Scenario":"ae83a502b28cdca4da6a56f7814a709c621f1f6ff429cb3cbfa0c2e98cfc4676","Risk":"1584803c00c17c24edf4176b50037e572a1c667ce7b943668a5b824ab0aa9bd6","Work":"c3c50bc1c1c43af671a6e4f72b474b4eb8e159b057e24dbc15104e9c64dba0d8","Design":"2bca3ca37cac3c38ce6ef8dbfafa0ff02010407b1b460e14b2e95a1b29838409","Acceptance":"a1305a8001010d8252f4015bc4e4015b114f1280ae146c1a6ca72c5c9f276835","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"08c2d9bf35be7fbfddd9bcb69be672bc755daafa19498c9e361dc5dbf73ff091"}
---
# Compose the effective workflow once

## Scenario

A project patches the bundled workflow, then a command-line patch moves a skill to another directory. Discovery must read the skill and its companions from the layer that supplied the final directory. Compilation and review must use that same composition. If the project instead declares an unknown document type, discovery must report the bad type and its location, not say there are no files.

## Risk

Users: Workflow authors, CLI and library callers, setup users and the CI suite selector.
Threats: Separate interpretations can hide a bad layer, read the wrong skill or identify a different policy in review. Reusing stale bytes at commit could miss a configuration change.
Scale: One bundled or project base, ordered project and explicit patches, and the referenced files within existing loader limits.
Good enough: One layering decision per load, matching provenance and resource paths, a located refusal before use, and independent checks of current bytes before writes.

## Work

- involved | Extract effective workflow composition in configuration.dart and use it in loadWorkflow. Cover base choice, layer order, directory origins, policy hashes and located failures without changing the public loader contract.
- involved | Share the composition across disk discovery and compilation in the CLI, setup and CI preflight. Remove both setup layering copies, reject unknown types at discovery, and verify companion resolution, setup isolation, work counts and pre-commit rereads.

## Design

### [triage] Scope

components: yes | lib/src/cli.dart:207 | Configuration, disk discovery, setup and CI must agree on one interpretation and on the new discovery error.
state: no | lib/src/configuration.dart:201 | The result lives only for this load. No stored format, receipt or digest contract changes.
concurrency: no | lib/src/engine.dart:4768 | Keep the existing fresh pre-commit check and lock order. No shared cache or new writer.
boundary: no | lib/src/setup.dart:283 | Reuse existing YAML, disk, pin and provider checks. No new input, grant, file access or public interface.
volume: no | tool/test_target.dart:353 | The same bounded inputs are processed fewer times.
harm: no | lib/src/setup.dart:294 | Bad types already stop compilation before publication. Discovery now refuses earlier; no new destructive operation or authority.

### [context] Where the copies disagree

At 51986bc, lib/src/configuration.dart:107 builds policy sources and retains patch context. lib/src/setup.dart:58 returns an empty list for an unknown project type; the separate setup compiler near line 502 rejects it without the line number. Setup as a whole already fails. The normal CLI at lib/src/cli.dart:207 and CI at tool/test_target.dart:353 collect resources and then repeat composition in loadWorkflow. The callback at lib/src/cli.dart:196 is a separate freshness check, not a second consumer of the initial bytes.

### [decisions] One interpretation of each layer

Use the loader's rules. No project means bundled default.yaml. A project workflow replaces it; a project patch follows it. Apply explicit patches in argument order in all three cases. Keep display names for diagnostics and policy; use normalized layer names to find parent directories from supplied disk paths, never infer disk access for in-memory sources. Preserve each node's source location through patching.

### [modules] What callers share

An internal composeEffectiveWorkflow in configuration.dart takes the optional project, ordered patches and optional disk locations. It owns source snapshots, parsing, base selection, patch application and provenance. Return the effective node, layer base directories, ordered policy names and SHA-256 hashes of original bytes, and the patch context and external source digests needed by the loader. Keep collections read-only for consumers. No file reads, provider calls or global cache here.

Keep loadWorkflow as the public in-memory entry. It composes and delegates to the same internal configured loader used with an already composed result by disk callers. Preserve resource copying, duplicate checks, provider validation, comparison, warnings and last-patch operation context on compilation errors. Disk discovery in setup.dart consumes the result, not raw YAML. Setup passes the same node and policy sources to the setup-only compiler in lib/src/workflow_loader.dart:345; it never resolves live providers. Keep file safety and pin checks in their existing modules.

### [interactions] Load before use

After existing argument checks, compose once, discover final resources once, then compile from that result. Share the disk loading path between runCli and the CI preflight without changing checkout checks or suite selection. Setup keeps help and usage ahead of compilation and validates before staging. Resolve SKILL.md and declared companions beside the final directory's declaring layer, even when another patch edits other fields. Bundled skills stay bundled. Keep link, collision, missing-file and digest refusals.

### [state] Prove freshness separately

Policy lists the actual base then every applied layer in order, never skill files. The write guard instead compares external project and patch sources followed by referenced external resources in existing order, not the bundled base. On reread, read the project and patches anew, including checking for a newly present project. Reuse the initial resource plan to reread files with the same path checks; a changed layer already invalidates the write and need not be reinterpreted. Never substitute saved bytes for current ones. A changed, missing or unreadable input still produces workflow.configuration_changed and no commit.

### [limits] Fail at the source

A missing, non-scalar or unknown project type throws the loader's FormatException with source, type line (document line if absent), expected workflow or patch and observed value. Do not treat this as an empty skills list. Valid absence of disk skills still yields none. Preserve parser and patch limits and errors. Normal CLI and setup return code 1 with workflow.invalid for invalid initial types; CI fails preflight before launching suites. No changes to workflow syntax, stored records, installation recovery or plugin policy.

### [verification] Observe results and count work

After acceptance, lock separate new suites to the two generated tasks. Use self-contained in-memory sources to compare composed origins, ordered hashes, loader policy and patch diagnostics. Exercise the disk path with isolated temporary fixtures for a moved skill and companion, invalid type and changed files. Count composition calls through an internal callable at the shared load seam, not elapsed time or source text. Check the setup compiler needs no live provider and setup leaves destinations untouched on refusal. Exercise preflight without launching a full suite locally; full runs and skill tests stay on CI.

## Acceptance

- The bundled base, replacement workflow and project patch each compose with ordered explicit patches. Later operations see earlier edits. Policy names and raw-byte hashes match the actual layers in order in both compilation modes; normal compilation retains last-operation diagnostics.
- A configured CLI load, setup load or CI preflight composes once, not once per consumer. Discovery and compilation agree on final layer-relative skills and companions. Existing bad pins and unsafe paths still fail before installation, and setup starts no plugin.
- Invalid project types fail at composition with the source and line, including during discovery. CLI and setup report workflow.invalid and exit 1; CI launches no suites. A valid workflow with no disk skills remains usable.
- A write with unchanged inputs succeeds without reapplying patches. A project appearing or disappearing, changed patch bytes, or a changed or removed referenced skill or companion before commit refuses the write with workflow.configuration_changed.

## Open questions

None.

## Notes

Owner decision 570: reject unknown types at discovery. Owner acceptance follows independent review; task IDs and test locks follow release. The separate prime change waits for this setup work.
