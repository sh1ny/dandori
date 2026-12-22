---
format: 3
id: "p-fc48af457dd80ae8e80a065fa42f4231"
kind: "plan"
status: "review"
summary: "Move code review, CI evidence, test locks and proposal policy into the selected workflow. Bind actor roles and preserve existing histories and agent JSON."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:27:38Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:27:55Z","cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"726dd9870174a05a9ea7481c029f4794d4e151329bab79d2cf6e5bbd37c0874c","structure":"2b97bfd0f2f771b3b4fc5d4831ff9aad17cdc71876b9969efd49ec3f7aeaaaab","Why":"010ddc03e852092c3ab3c770f1e73f207a08a85d8d1e73544abdf232ec41a047","What":"cc039a4b280d9623e06c4a9ff402dffbdeb07ce174738003da5b16e0f10e5c4e","Risk":"cea4ebaf224cf53ba3b692106859d17aac67fbca4acb834811cf9d3b0b19fc9e","Plan":"322278c17f0db7b5de39497d77913b9041dd5601a5d9b4e2be07e9ffe0501474","Design":"e5777f87c84365812693616b884fd990fbeb2328f8cbce0fe2bd82f025669dd7","Acceptance":"3a810355dad3c12f9053c64080cd2efb2a1a10aca8797a13a29a79d024f7bada","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"8ba8d0788e8d53b23a84ee8b1394880d55dee7f039dd86ffd7656931062f715d"}
---
# Move code review and test locks out of the engine

## Why

A workflow can replace Dandori's checks and still inherit its reviewer rules at load time. The graph checks test manifests before the workflow's own checks run. Even an unrelated approval with a field called candidate can trigger a Git lookup. A module choice must govern the whole command, including replay and advice about what to do next.

## What

Part II of delivery 13 moves code review, finish evidence, test locks and proposal policy behind the module interface from p-d0bf49b2. Keep the default commands, agent JSON, history, locks and digests. Give other workflows their own actor roles. Reject a review route that can write a history the same workflow refuses to replay.

We defend against an agent running commands out of order or submitting stale or malformed reports, bad workflow configuration, and mistakes by trusted module authors such as duplicate names, missing fields and wrong types. We trust installed Dart code. We do not defend against malicious modules, deliberate forgery of records or evidence, a hostile local user, edits beyond today's check coverage or writers on several machines.

Part III owns generic recoverable batches and quick-change release. No attested confirmation, story delivery, depth, new reviewer selection, finding triage or verdicts, GitHub publication, external plugin changes or hooks for future features. Plans 14, 3, 5, 6 and 7 make those decisions separately. Keep today's terminal and external approvals and local CI evidence.

## Risk

Users: Owners reopening old stores, agents acting on JSON, CI selecting locked suites, workflow authors and Dart hosts running several workflows.
Threats: A missed replay check can clear a blocker or retire a live suite. A stale approval can cover the wrong tree. A loader or hint can impose review on an unrelated workflow.
Scale: One composition per effective workflow, all formats and history prefixes in the merged store, all claims on each locked path, and one Git comparison per existing comparison call.
Good enough: High risk. No migration or weaker validation. Keep default wire order, diagnostics, evidence, replay and recovery. Reject broken bindings before use and stale approvals before writing. No extra Git calls, provider calls or graph scans per item.

## Plan

Review this plan against part I at 6ce12a6, not an assumed final API. After PR #19 merges, complete the recheck below before breakdown, failing tests or implementation. Resolve changes through plan review before owner acceptance. Only the owner accepts, changes scope or merges. Review the breakdown and formatted failing tests before locking. Opus 5.6 reviews this design and a fresh Opus 5.6 worker builds it. Astra reviews the code. Check the golden rule at design review, code review and the PR gate. Stop after two design or three code rounds and take remaining blockers to the owner. Part III follows this change, then plan 14 and plan 3.

## Design

### [triage] Where a mistake matters

components: yes | lib/src/core/checks.dart:232 | One registration must reach the loader, writer, replay and guidance.
state: yes | lib/src/code_review.dart:2370 | Old verdicts must reconstruct the same open blockers and route.
concurrency: yes | lib/src/engine.dart:3613 | HEAD can change during an approval prompt.
boundary: yes | lib/src/workflow_loader.dart:2764 | A bad workflow can send a verdict to the wrong destination.
volume: yes | lib/src/test_lock.dart:160 | Retirement needs all claims, not a scan of all records per task.
harm: yes | lib/src/code_review.dart:2965 | Accepting CI for another tree could close unreviewed work.

### [context] What remains at 6ce12a6

The December 21 audit used 93b0a02. Locations here refer to 6ce12a6 under lib/src. modules/default/shipped_modules.dart already names the handlers. Moving their registration again would not fix A1. core/checks.dart still has richer internal checks than core/modules.dart exposes. workflow_loader.dart:2198, 2539, 2608-2910 and 3646 enforce policy independently. graph.dart:650 calls validateTestLockGraph directly. discovery.dart:1348 even chooses a lock action before considering live children. A description alone cannot replace that decision.

A8 changed since the audit. Review policy requires an always attachment, a cycle with an effective limit and a same-format release step. A standalone cycle does not. Part I owns cycles, verdictRole, reviewers where already moved, plan verdicts and the first output registrations. Keep those implementations. Part II completes their code-side consumers.

### [decisions] One selected workflow

Keep the shipped cycles and default IDs. Use separate files under modules/default for code review, comparison, locks, proposal policy and their descriptions, not new selectable IDs. The v1 host still supplies the historical profile on omission. An empty list means no modules. Never select by name of a field, kind or command. A binding activates behavior, not installation. No core branch on module ID, second registry, global fallback or default implementation behind a neutral filename.

Run shipped code through the same registration and validation path as a host module. Extend the public contracts only where the merged interface lacks a capability used here. Replace corresponding internal-only paths, not the narrow views. Keep real execution in the guarded core libraries. Existing direct Dart inputs, including ActorRole constants in test/custom_workflow_test.dart and imported policy helpers used by locked tests and CI tools, can enter through host libraries at their old paths. Translate once to bound values or export the moved implementation there. No core import of those adapters.

### [modules] Declare dependencies and policy inputs

Add a list of required module IDs to WorkflowModule and allow the same declaration on a registration that needs another module only when bound. Validate unconditional dependencies for every selected module and conditional ones for each used registration. For example, default review bindings consuming cycle data require cycles. Selecting default for openQuestions alone must still work without cycles. A declaration never selects a module. Reject invalid, duplicate, self, missing and cyclic requirements before providers. Resolve against the complete selection, not the preceding entries. Keep selection order for registration and output, even for [default, cycles].

Use the merged schema scopes and ModuleWorkflowView.extension. Decode local fields first, then resolve references against immutable compiled values by owner ID, scope, enclosing identity and key. Distinguish two formats of the same kind and steps in different formats. Keep the existing workflow lookup for own fields. Give a consumer access to its own and directly declared inputs, not another module's replay or mutable compiler. Check required references and expected type at binding. Absence of an optional value stays distinct from a missing owner. A bad declaration or decoder returns a located Diagnostic with rule, field, reason and repair. Keep duplicate-owner, unknown-key and patch errors at their source. Use one declaration for patch selectors, optional leaves, type checks and compilation, including workflow_patches.dart's reviewer, attachment and raise lists. Preserve patch order and source digests.

For A8, A9 and A11 move selection, choices, release, reviewer attachments and skill references, raiseRules, acceptanceMinimum and testLock out of core model fields, constructors, copies and loader tables. Use part I's reviewer and cycle owners, not parallel tables. Preserve attachment order, always/minimum ranks, default/explicit/auto, choice membership, and validation of every supplied setting even when overridden. Keep the predicates for changedLines, pathSegment, exactPath, addedText and pluginBinding with the shipped comparison code. A custom owner of the same field names supplies its own grammar when default is absent.

Split A11 by use. The proposal and code modules consume the existing level, trigger, design profile and rating data through the same immutable compiled format settings as triage.dart. No duplicate ranking tables. Move policy-only lookups and validation into the module. Leave the shared format declarations needed independently by codec.dart:1114-1241 and triage.dart:370-438 with their existing grammar until the E1/E3 format change. Removing them now would change validation of records without review. Part III keeps minWork, maxWork, generatedChildKind, rated child derivation and the release receipt. A step's code release target is not that receipt.

### [roles] Workflow roles and identity checks

G1 joins this part by owner decision. Extend the top-level roles list. Keep bare IDs for read roles as in test/support/seam_editorial.dart. Allow a role entry with id and identity for use on transitions, edits and imports. For example, an editor can use the creator-pair rule under its own name. Resolve readCommands.actorRole against declared IDs. Reject duplicate IDs across both forms, unknown rules, undeclared roles and a read-only role used for a write. Keep role declarations fixed across patches like module selection. Validate actor references after patches.

Supply the seven legacy write declarations as v1 host data even for an empty module selection and for workflows with bare read roles. Keep explicit read membership separate. A read ID matching a legacy role may label a read without changing write authority. Never let a declaration weaken an existing v1 write binding. Use the merged shipped declarations where present. Do not edit bundled workflow bytes to add defaults. Support existing camel-case IDs through the v1 adapter.

Replace the core ActorRole enum with a bound role ID and generic identity constraint. Preserve integrity.dart:1078 exactly: author and reviewer allow any actor, creator matches the creation pair, directPerson forbids an agent, owner requires the root person without an agent, assignee checks the effective person, authorOrOwner accepts the creation pair or the direct owner. Keep deferred owner and assignment checks until graph replay. Independence belongs to distinctReviewer, not the label. Use the same values for live checks, offline replay, restricted actions, help, argv, missing inputs and prime grouping. Keep legacy labels and placeholders in host data, including creator displayed as author and breakdown's author label. New roles display their ID. Do not confuse acting roles with the reviewer roster.

### [interactions] From a command to a sealed event

Use the existing check phases in core/checks.dart. Where necessary expose their equivalents on ModuleCheck and ModuleReadStep through read-only contexts. Supply only bound data, actor, options, event position, current item, immutable graph and the existing asynchronous ComparisonSource where needed. Keep graph.byId[id].item. Return diagnostics or staged evidence, section edits, result fields and prompt contributions under the existing collision and ownership rules. Validate required shapes and types before publishing. Keep provider and Git work outside the store lock. Never expose a mutable graph, registry or codec to a public callback.

For A2 and A4 move prepareCodeReviewSubmitAsync, runCodeReviewPacketReadStep, verdict preparation and fold, reassignment, authorization, revision, acceptance, finish and their replay together. Keep the shared finding policy from part I. Move comparison_scope.dart's policy with them because it computes raises and CI checkout facts. Only code review and test locks import it at the pin. Keep one implementation of filtering, reviewed-tree digests, pinned bases, citations and lockBaseline. Preserve exclusions, byte limits, binary handling, Git call order, actor exclusions, roster order, carry-over, risk floors, report validation order and renamed evidence fields. Preserve packet keys including riskBar, scenario and acceptance. A4 moves the vocabulary, not the wire format.

For A3 keep the existing finishEvidence and offline checks in the module. Require the same pass position, candidate, URL, runId, attempt, tested commit and successful conclusion. Keep direct and pr-merge checkout rules, including PR and head proof. No network verification or new forge adapter. Keep CI selection in tool/ci_suites.dart and path validation in tool/test_target.dart using the same moved lock functions.

For A10 let approval preparation return an optional asynchronous recheck bound to the prepared subject. Keep it with that preparation, never in the record. Invoke it once after successful terminal or external confirmation at engine.dart:3613, before proceeding to publication. No recheck on preview, denial or offline replay. The code acceptance registration captures the candidate and compares HEAD, returning code_review.head_mismatch or code_review.git_error as today. A generic approval with a candidate key does nothing special. Keep the existing subject, receipt, lock grant proof, configuration reread, actor and revision checks after reacquiring the lock. A failure writes nothing.

### [state] Replay and route selection

Use fresh module state per record and replay. Fold in event order, validate before installing a new state, and expose immutable projections only to the owning callbacks. Preserve exact evidence keys and event positions. Never rerun Git, approvals or providers offline. Preserve first-submit report.policy including step, limit, release, roster inputs, raises and sources. Keep cyclePolicy independent. Use legacyRounds for unpinned limits and the existing step fallback for old releases. Keep total and batch counts distinct through withdraw, revise, handoff and authorization. A settings change cannot rewrite a pin.

Fix the c-1e159a63 round-two case in the bound module's final load validation. For request verdicts and revisions checked by _validateCodeReleaseRoute, group ordered edges by transition and source step. Reject an ungated fallback to a different destination before a later edge gated by the bound codeReviewRelease check. Inspect resolved gate checks, not a literal gate ID, command, status or current release spelling. Check all alternatives because a pinned release may differ from today's choice. Locate both edges. Leave unrelated workflows and edges from different sources alone. Keep first-passing selection in graph_eval.dart. Share _shouldEnterCodeRelease between live gate, fold and replay. Keep the existing replay refusal for an inconsistent destination. Never repair old history by reordering it.

For A6 move prepareProposalPolicy, replayProposalPolicy, owner acceptance, below-minimum gate and prompt out of review.dart and release.dart into the shipped policy code. Preserve rated work and triage inputs, monotone maximum risk, acceptance floor and pinned source order. The review packet, code floor and advice read that one state. release.dart:427 also reads pinned sources during failed reconstruction. Keep the drift diagnostic at the same failure sites. Have the bound proposal check supply the immutable source list through the existing replay projection, or a narrow source accessor on that registration if absent. Release recovery compares those sources without importing review or reading private state keys. Keep generated child IDs in code acceptance. Do not move or redesign recovery here.

### [locks] Validate once and keep the right next action

For D4 move directory, marker, size bounds and transition pairing to the format extension. A configured format needs exactly one manifest transition. A manifest, grant or upgrade requires the matching format setting and a grant needs approvalPurpose. Match bound registrations, not names another module can reuse. Preserve ancestorTestLocked and testLocked on their existing paths. Keep manifest, grant and upgrade digests, pending lines, associations, ancestry checks, retirement proofs and the stored task key. D2's Dart suffix and D3's wording move with the implementation but do not change. Configurable suite matching and wording remain separate work.

For D1 invoke a bound graph invariant once on the provisional graph at graph.dart:650 before the per-status invariants. Register it with the manifest binding, deduplicate across formats and skip it if unused. The current stateInvariant flag alone misses records that have left the manifest status and repeats cross-record work. Supply the immutable item and child index and the owner's replay view. Return ordered diagnostics. Keep validateTestLockGraph's sorted walk, direct child checks and one claims index across units, including dropped owners and conflicting retirements. No per-item graph rebuild.

B1 to B3 use part I's descriptions and read choices. Move the remaining lock priority decision out of buildWaitingParentGuidanceDetails. If part I has no prerequisite selector, let a bound check nominate its own transition as a pending prerequisite on a live parent. Use the manifest check when unlocked and in a source or blocked status, even with no children or live children. Keep the current parent eligibility checks first. Otherwise use normal completion selection. Core resolves the declared transition, tests availability and renders the prerequisite, never granting permission. Descriptions cannot select actions.

Use the same selected read option and latest submission for hints and prime. Keep show and next tier, risk and triage with the proposal floor. Keep waiting review, reviewers, ci including dispatchAtPassHead and runBeforeNextStory, openBlockers, round and roundLimit. Preserve omission, anchors, types and order, terminal escaping and the 8192-byte session limit. A missing or invalid contribution fails the read without partial output. Do not prepare, rescan or contact providers for display.

### [imports] Exact dependency budget

At 6ce12a6 the actual direct edges into the four deferred files are below. Names are relative to lib/src with .dart implied. This is not the larger _deferred allowance in test/seam_import_test.dart.

- core/checks imports release.
- code_review imports release, test_lock and triage.
- codec imports triage.
- discovery imports code_review, release, test_lock and triage.
- engine imports release and triage.
- graph imports release and test_lock.
- guarded_commit imports release.
- release imports triage.
- workflow_loader imports test_lock.
- modules/default/shipped_modules imports code_review, release and test_lock. This is a module caller, not a core exception.

At this pin discovery and release also import review, as do code_review and the shipped registration. The first two are not permitted exceptions. Part I must close paths to the host and shipped implementation, including through checks.dart. Recheck actual resolved paths after merge.

Target maximum after II: core/checks, discovery, engine, graph and guarded_commit to release, and codec, engine and release to triage. Remove any already gone. No core edge to code_review, test_lock, review, shipped comparison policy or a host. Part III removes release and the generation uses of triage. The codec edge belongs to E3. Require exact set equality in a companion guard over the merged implementation paths. Fail on stale as well as added edges. Follow imports, exports, parts, conditional and package URIs transitively. Keep the locked guard intact. Extend coverage of the public callback type graph to static methods, fields, accessors and enum constants as well as inherited, constructor, generic and record members. Test a hidden role constant and a neutral preview member. No host alias or wildcard in the core path list.

### [recheck] Recheck after part I merges

Record the merged SHA and results through the CLI before breakdown, tests or build. Check the following against main, not the moving PR branch. If a promised behavior is missing or incompatible, stop for a revised design rather than adding a second path. Recount size and resolve scope changes with the owner.

- Present: core/modules.dart has WorkflowModule, ModuleCheck snapshot and replay, ModuleReadStep, ModuleTarget, ModuleDescription, ModuleRule, ModuleWorkflowView.extension and resolveModuleSelection. core/configuration_types.dart has ComparisonSource. core/checks.dart has InternalWorkflowModule and the richer RegisteredCheck phases. t-4c32e7b7 is done. t-b2cfb661 and t-597d8bd4 are active. Reconcile actual public exports, schema scopes, immutable views and diagnostics with seam_selection, seam_registration, seam_contract, seam_editorial and seam_review_fixes tests. Reuse any dependency or preparation support that lands. Drop proposed extensions it covers.
- Promised: t-18fdc814, t-990d2dbe and t-6af0ba72 finish copies, host separation and the approval fence. Check configuration.dart, workflow_loader.dart, workflow.dart, skills.dart, codec.dart, guarded_commit.dart and seam_binding and seam_guard tests. Locate the real sync, async and setup compilers and publication boundary. Attach validation and recheck there if names move.
- Present: shipped_modules.dart registers cycles and default. Promised: t-7bb777bc, t-22f61cdb and t-7a910d58 move cycle settings, reviewers, verdictRole, packets and the shared fold. t-1bc3506a and t-bdaa4129 cover section validation and locked questions. Check seam_review, seam_section, named_cycles, cycle_verdict and cycle_handoff tests. Bind to the actual owners and evidence declarations. Keep default-only questions and cycles-only workflows working. Revisit conditional dependencies if ownership changes.
- Present: roles and readCommands.actorRole parse in workflow_loader.dart:1302, but ActorRole and hard-coded hints remain. Promised: t-6afb2baa, t-f0413827, t-ae6e49dc and t-cf80709f finish slots, waiting, choices and prime. Check discovery.dart, prime.dart, seam_guidance and seam_output tests and test/support/seam_6915c8f.json. Reuse merged anchors, role syntax, lock priority and captures. Adapt only remaining readers and missing fixture cases.
- Present: test/seam_import_test.dart skips static members and tolerates stale edges. test/support/seam_core_paths.json names src/core/configuration_types.dart and src/core/modules.dart. t-f08d348d and t-34d4de5a still owe the final reachable roots, resources and integrated proof. Rebuild the exact list above using the merged paths and remove closed exceptions. Never grandfather a new host or module path.
- Present: seam_prefix and seam_comparison tests. tool/compare_workflow_replay.dart is a stub. t-d6b8e1fd promises the read-only tool and mise task. Check actual arguments and state mapping. Recapture the replay baseline and before JSON on merged main. Replace obsolete adapters, never skip unknown state. A missing comparison or unexplained mismatch blocks the build baseline.

### [limits] Size and order

Estimate for one independently mergeable PR, not a breakdown: 20 tasks in 4 groups. First capture compatibility and bind roles and dependencies. Then move policy settings and proposal state. Next move locks and comparison, then code review, guidance and the final guards. Three changed capabilities: module composition and roles, review and proposal decisions, and test-lock enforcement. No spec files. Allow 235 KB handwritten changes including tools and guides, 100 KB tests and fixtures, 65 KB generated bundle and 120 KB planning records. About 520 KB of diff and 175,000 review tokens including context, counting unchanged file moves as renames. The earlier 16-task, 95,000-token estimate omitted the role migration and extra guards. Recalculate on merged main, especially rename detection for code_review.dart and test_lock.dart. Stop at half again the estimate or a size limit and return a split to the owner.

### [verification] Prove behavior before moving it

Capture deterministic default JSON with the merged pre-change runner into self-contained test fixtures. Reuse matching part I captures. Record key sequences explicitly at each object, types, non-prose values, choices and omissions, not map equality alone. Cover show, ready next, waiting before and after lock, review, completion, parent hints, packets, approval previews, restricted actions, absent and live prime and session projections. Compare command structure, rule IDs and byte bounds, never prose. Run a public editorial workflow with renamed roles and unrelated fields, a core-only workflow reusing default names, and interleaved runners with different settings. Test missing dependencies, cycles, bad scope and type, shadowing, patch errors and wrong actor pairs at load, live and replay as applicable. Exercise direct legacy constructors and workflow copies.

Exercise renamed review steps with the fallback first and last, multiple release destinations, independent sources, request and revise, below and at the limit, pinned and legacy histories. Bad order fails at load before any provider. Run check after every successful write. Cover wrong actors, duplicate roles, stale revisions and candidates, malformed reports, bad citations, outstanding blockers, carry-over and reassignment. Verify both checkout modes and reject stale pass, wrong tree and failed CI. Move HEAD during terminal and external confirmation using event barriers. Cover unreadable HEAD, a non-code subject named candidate and configuration drift. Assert no changed bytes or extra calls on refusal.

Run proposal resubmission, floor changes, direct release, owner gating and pending repair with source drift. Exercise invalid lock pairing, manifest and grant changes, upgrades, non-child associations, cross-unit retirement conflicts and CI selection. Include a later status with no manifest edge. Count one claim collection per graph validation. Keep existing planning_proposal, planning_release, planning_recovery, planning_manifest, planning_grant, git_lock_binding, git_lock_upgrade, ci_suite_selection, semantics_replay, semantics_fold, semantics_citations, semantics_finish and approval provider suites green. Test names here and above refer to test/*_test.dart.

Outside tests, freeze merged main's complete tracked store by ID and blob and run part I's read-only comparison on that baseline against itself, then against the candidate. Use identical input bytes and policy sources in isolated snapshots. Map every state key explicitly, including code, locks, proposal, cycles and release. Compare every nonempty prefix and full graph, ordered diagnostics, actors, positions, blockers, pins, locks, seals, revisions and digests. Report both SHAs, inventory digest, record and prefix counts and differences. Missing, duplicate or unmapped rows fail. Repeat on a changed baseline. Run CLI check on the integrated store.

Use in-memory stores, one injected clock per test, fixtures and shipped executable inputs only. Never read project records or human documents in tests. Keep real process and lock cases isolated with explicit paths, working directories and environments. Await acknowledgements, exit and handle closure before cleanup. No sleeps, timing assertions or retries. Only generous outer hang guards. Run the gaming check before dependency work, analysis or targeted mise tests. Format before locking. Full Windows, macOS and Linux suites only on CI. Do not weaken locked tests. Document the module and role contracts in the workflow guide.

## Acceptance

- A non-default workflow can bind its own roles, checks, fields and read choices without default review, Git or lock behavior. Invalid bindings fail before use. The v1 fixtures retain their permissions and outputs.
- No core import reaches shipped policy. The exact remaining exceptions match the approved list. Static and enum leaks fail the guard. No new default rule appears in graph execution, patching or event keys.
- Bad review edge order fails at load. Successful custom and default routes pass check. Stale approval, report, CI and lock evidence cannot publish a change.
- Captured output, lock selection, proposal floors, release recovery and every replay prefix agree with merged main. The comparison reports zero differences and the integrated store passes check.
- The recheck, targeted fixtures and three-platform CI pass without changing protected expectations. No acceptance, migration or resealing is required for existing records.

## Open questions

None.

## Notes

The planning reference is PR #19 at 6ce12a6. No part I branch content is merged here. The owner deferred import accounting, dependencies and before-output captures from round two of p-d0bf49b2 and added the actor-role and release-order follow-ups.
