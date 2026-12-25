---
format: 3
id: "p-a732f2166ec53a5d400c230b04f2ad39"
kind: "plan"
status: "review"
summary: "Move task release settings and publication into the selected workflow"
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T13:07:46Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T13:08:06Z","cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"446996a5743144ddef1d77ebe579a023e90db349a94f94c0a87b4d39a649e163","structure":"949f2fe67d03f092d5069a39902f0cf20bec3c6150c0789c76c6bbbf4f8cdeed","Why":"c19ce2e4ae965efcb525703f111043f8e89b6c961aedda651b3ef8e78a49a75e","What":"3a9324c1402559562c5679b2f693e7ebbeb3ecd2f5505f0244ca6f6427e413f3","Risk":"bbe008acad58f43afe9a39afaeaf2a5adf891f6542bf6cb0a2c4d2849ef71809","Plan":"e32c5221be171222537372c209243373a193ece5e0b269e17268bd498ce29fbe","Design":"c2a6ca5b8cff5967cf79c46b1afb47ccf9f735e4365b1a9842b8ce6e3a2f6ab0","Acceptance":"4dd070eee6c803f70ade72de8f4ab7eed6606d6948984fa0967ff8db46eb2333","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Let the selected workflow create tasks when a quick change is released

## Why

A quick change can release three tasks. If Dandori stops after writing one, the next writer must recreate the other two under the names and digests the first writer promised. Today the engine counts rated bullets and names the receipt. Moving just the live writer would leave a different program in charge after a restart.

## What

Delivery 13-III.A moves the four format settings, the decision to issue a receipt, the content of the tasks and the receipt itself into the selected shipped module. Core supplies identity and creation history, validates the result and publishes through the current guarded writer. Repair calls the same producer. This PR must work on its own.

Keep the YAML paths, shipped workflow, schema and skill bytes, record format, event order, locks, seals, command JSON and recovery protocol. No record migration or resealing. Keep stores with incomplete generation mappings readable. Refuse unusable mappings when asked to create tasks. Two proposed exceptions to opening old custom configurations need the owner's decision in Design#changes.

Do not change the triage or section grammars, shared formats or role rules (E1/E3 and E2), approvals, story delivery (plan 3), confirmation mode (plan 14) or external plugins. No new public API, commands, YAML names, batch kinds, storage protocol, lock, retry, cache, journal or configuration flag. Design#later leaves reading and repair policy to III.B.

## Risk

Users: Owners reopening old checkouts, agents relying on command output, workflow authors and Dart hosts running different workflows together.
Threats: Process death between writes, two agents on one PC within the existing store lock, commands out of order, bad configuration or patches and mistakes by trusted module authors can lose work or publish records that cannot be replayed or repaired.
Scale: One existing parent and one to three tasks per shipped release. A store can have many pending parents. Check the new batch, not the initial bytes of all existing children.
Good enough: High risk. Preserve the bytes for equal inputs and recover the same missing set. No publication on a preparation failure. Exclude malicious modules, deliberate forgery, hostile local users, hand edits beyond today's check coverage, several machines writing one store and disk failure.

## Plan

Opus 5.6 reviews this plan in at most two rounds. Only the owner accepts a passing revision, including Design#changes and Design#locks. Then Astra prepares the breakdown and failing tests. Review coverage and formatting before locking. A fresh Opus 5.6 builder implements it. Astra reviews code, at most three rounds per story. Finish each story at its reviewed commit before starting the next story's code. Only the owner may change scope, pass a limit or merge.

From round two, check fixes and their effects. Block only on a missed requirement, harm within Risk or a regression on main. Give the steps and the broken rule. Record other notes once. Ask what can be deleted. Stop for the owner at the cap with open blockers or if a fix needs new machinery. A final text check may only confirm a reviewer's own supplied passages. Check the golden rule at design review, code review and the PR gate.

## Design

### [triage] Where faults matter

components: yes | lib/src/engine.dart:3214 | Three transition paths and the writer must agree on one batch.
state: yes | lib/src/integrity.dart:574 | A wrong evidence key invalidates stored history.
concurrency: yes | lib/src/guarded_commit.dart:1815 | Another agent can finish repair before publication resumes.
boundary: yes | lib/src/workflow_loader.dart:2471 | Moving a key changes who may set it and which stores open.
volume: yes | lib/src/release.dart:208 | Rebuilding the claims index for each draft would rescan unrelated histories.
harm: yes | lib/src/release.dart:545 | A different digest can permanently strand a missing task.

### [context] Requirements and ownership

Base d6dfad4bd0f908b208acefd6ea41d3cc1ec50bd9. Paths below are under lib/src unless qualified. Audit P4 and A11 used 93b0a02. Parts I and II are on main. The review step's release destination belongs to review policy, not child creation.

1. C5 and the generation part of A11. Move minWork, maxWork, generatedChildKind and generatedChildFormat out of core/workflow.dart:524-527,567-570 and workflow_loader.dart:152-155,625-628,653-656,2471-2517,2535-2538,2595-2633,3645-3648,3696-3699. Preserve limits in codec.dart:1345 and triage.dart:429, including formats without generation.
2. C1. Replace _prepareReleaseIfNeeded at engine.dart:3214,3767,3933,4442. Core must not decide the number of tasks, inspect ratings or choose a destination by command name.
3. C2. Separate mapping and receipt policy at release.dart:48-173 from allocation, creation events, encoding and hashing. Keep one derivation, including reconstruction at :445-610. The module owns what goes in each draft, not how it reaches disk.
4. C3. Replace the event exceptions at engine.dart:4399 and integrity.dart:574 with the same bound evidence rule. Prevent competing writers from overwriting the result. Prove that the new event can drive repair before publishing the parent.
5. Keep C4 working without claiming to close it. Preserve all remaining consumers, old histories and interrupted writes. Remove just one core import exception in this PR.

### [decisions] Use the compiler and writer we have

Use the existing v1 catalog and ModuleFragment scalar declarations, scoped extension maps, internal validators, registry, typed Dart records, DocumentCodec, crypto and GuardedPublish. The SDK supplies immutable collections and JSON. The pub.dev search for dandori returned no workflow adapter. Neither a generic transaction nor a filesystem batch API can replace the visible parent-first prefixes, Markdown codec, index and replay contract. No dependency or copied code. A second format model would duplicate KindSpec, SectionSpec, CustomFieldSpec and Workflow.resolveKind and still miss overrides.

Select through shippedDefaultModule in modules/default/shipped_modules.dart:248. Omitted modules still selects cycles and default in v1. Explicit empty selects neither. Patches cannot select modules. Do not select by field spelling, command, receipt appearance or a core test for a module ID. Keep the four definitions and their validation in modules/default, with the mapping and receipt functions in release.dart as shipped policy. Do not import modules/default from release.dart while core still reaches it.

Declare four optional patchable format scalars. Decode the plain value, not a workflow. Validate after composition with internalWorkflowValidators, before skills and external provider discovery in both compiler paths. Use the same catalog in disk patches, setup, sync and async loads and the cached default. Carry scopedExtensions and extensions through skill and read-command copies. Keep the selected registration in buildRegistryForModules and extendWithHandlers. Use the existing explicit, bound, host default, core registry precedence and reject mismatched explicit and bound registries.

Use the enclosing kind and format IDs for the path kinds[id=K].formats[id=F]. Check supplied entries, including null, against the reachable definitions. Use resolveKind on the actual numeric version, including a Dart override at the global version. Enumerate the union of the base version and versions.keys and resolve each, not allKindSpecs alone. Never infer the target from createFormat. A bare Dart base with no formatNumber uses the workflow version. A versioned override uses its map key. Do not inherit settings by kind, section spelling or position.

For both YAML and Dart, absent minWork means the parser minimum of one, absent maxWork means no upper limit. Each supplied bound must be an int at least one, in order, on a rated list. Missing both target settings means no production. Otherwise require both, a nonblank String kind among allowedChildren and an int version resolving to that kind, plus a rated source. Explicit null and wrong types are invalid for each key. Keep the loader's existing single rated section and declared rating scale checks. As at workflow_loader.dart:2617, each target section needs a checklist or detail shape, the description name, a criteria role with source criteria, or defaultText. Keep the reason containing `has no generation source or defaultText` for release_recovery_extra_test.dart:91. Do not check whether the whole mapping will work at load.

### [modules] The internal contract

Add one optional internalFormatPolicy function on InternalWorkflowModule and carry it with its owner on CheckRegistry. A public section validator sees only body, location, name and shape. A transition prepare check runs before the final target and cannot allocate IDs, define exact replay evidence or run in recovery. A graph invariant runs too late. Do not register the existing ratedBulletList shape again or hide production on an unrelated check. Only one selected internal provider here. Reject a second with modules.duplicate_owner. No new public WorkflowModule member, export or plugin hook. Mark the function and registry access internal, including in comments for src users. A Dart host can reach inferred registry members. Do not promise language-level secrecy.

Use two internal record aliases in core/checks.dart. FormatPolicy holds optional section counts keyed by resolved section ID, with minimum and maximum, and an optional ChildProduction. The counts let two existing parsers share the same limits without depending on the producer. ChildProduction holds target kind name and version, evidence key, requiresEvidence, derive, seal and readSeal. The target lets core resolve and check identity itself. The key and predicate supply the exact event contract. The three functions separate content from generated IDs and let core check the actual receipt independently. No separate source, draft, entry, error, inspection or pending classes.

The registry resolves policy for the supplied resolved kind and version, or no policy if absent. Use the existing trusted internal validation access to read resolved declarations. For settings use workflowViewForModule with ModuleInputs for this owner and the exact path. Do not expose unrelated extensions. Resolve by direct lookups on use, not a global table or another graph walk. Keep validation of all supplied paths in the existing validation phase. The shipped binder uses the source and resolved target declarations, summary name and limit and shared grammar declarations. Capture only the values it needs. Treat compiler collections as read-only. For Dart-built declarations copy the consumed mutable lists, sets and maps into immutable collections before exposing them or closing over them. Use existing declaration types, not raw YAML or another model. Do not hand a mutable Workflow, graph, registry, codec, store or writer to production callbacks. Do not rely on final to freeze nested host data.

Have codec.dart and evaluateItemTriage pass the resolved section's counts to the same parseRatedBulletList call, using neutral argument names. Keep the current fences, syntax and error order. Thread the effective registry through integrity checks, replace and graph-based triage callers when explicit. Standalone codec calls resolve it from the codec. Keep the no-kind section calls in graph_eval.dart:695 and modules/default/plan_review_verdict.dart:1457 grammar-only as today. Final record validation enforces the format bounds. Do not retroactively apply today's counts to saved review snapshots.

The following functions are synchronous. Use plain Dart arguments and records. A thrown exception, malformed result or failed comparison stops the command before publication. Catch failures at the module boundary, not around the writer. Copy JSON-like results recursively before another callback can run. Check string keys and allowed value shapes before freezeModuleValue, which stringifies map keys. Freeze lists and Item maps with freezeItemForModule. Reject attempts to replace core fields. A retained input cannot edit the caller's data, and editing a retained output cannot alter an event or a later write. No change to unrelated provider or gate copies.

- requiresEvidence takes the previous status and the resolved destination. It closes over an immutable child-bearing status set. It needs no event map or graph.
- derive takes the frozen source Item, actor values and a pure parsing function bound to the runner's parseDesignBlocks. Return a Diagnostic or ordered Item drafts with only title, sections and non-core payload fields. Factor the existing triage calculation so the shipped producer and evaluateItemTriage share it with the same declarations, limits and parser. Keep virtual parsing. Return immutable parse results, not access to the codec. No IDs, timestamps, state edits or I/O from derive.
- seal takes the replay creator if present, timestamp and immutable ordered (id, digest) records. It returns Fields. readSeal takes the frozen new field value and projects the recorded creator, timestamp and ordered entries, or fails. This small inverse checks a new seal against independent inputs. Use the shipped receipt reader's field rules, not a second claims index. Do not run stricter new-output validation over old records.

### [interactions] From a transition to a checked batch

Use the selected source status and the to value that will go in the event, including a resolved restore. Replay uses its current status and that recorded to at integrity.dart:564-593. Neither guesses the route by running gates again. The shipped predicate requires release on entry into canHaveChildrenIn from outside it. Keep approval channel evidence, grants, bootstrap fields and optional fields independent. For a required event keep the exact-key check, not a new receipt schema check on historical events. Search earlier history for the first map under the bound key. Do not mint a second receipt or satisfy a new entry with the old one. Keep the existing re-entry refusal. Do not issue on a waiting pass, self-loop or resume within the set.

Keep the pinned proposal floor and threshold. Strictly below the minimum goes direct, equality or above waits for acceptance. Only the existing approval policy sets ownerAccepted. Keep root owner, assignee, creator pair, ownerless roots, external channels and historical approvals as on main. Do not read private policy state in core. The generic hasGrantedChildren is not a production signal.

On an issuing edge refuse overlap with base keys, approval, required, optional or bootstrap declarations at preparation, not workflow load. Check the selected binding against the transition and check or trigger writes before combining competing values, including synchronous and asynchronous preparation at engine.dart:4278,3385 and trigger merge at :3502-3575. Preserve earlier undeclared and protected output errors. Never overwrite. Pass the owned key and value separately to _buildTransitionCandidate. Insert it after ordinary optional evidence and before lock computation. Do not reserve a spelling globally. Preserve ordinary declared evidence on other edges. Replay still checks the recorded keys of old histories, not today's live producer restrictions.

Use one preparation path for the synchronous write, staged preview and fresh confirmed write. Use the pre-transition item, its replay creator, actor and one command timestamp. Keep triggers, external checks, prompts, providers and the existing after-approval recheck outside the lock. Preserve revision, actor, configuration, subject and snapshot checks. Preview validates but never repairs or writes. Rebuild on the fresh view after confirmation. Never reuse preview IDs or drafts.

For each source bullet in order, the shipped function copies the untruncated scope into title, configured summary and description, the rating into the target rating field and the profile's required design references and detail lines in order. Copy the triage block body. Use the same section precedence as release.dart:101, checklist then detail then description then criteria from the source then defaultText. Keep empty depends. If allowed, assign to the source item's assignee, then its owner, then the releasing person. Do not substitute effective root ownership. Use change-v1's configured task version 3, not creation version 2. Compare the finished drafts to the parsed source by count and position, including scope and rating, before returning. Do not count the output as the input. Calling a producer twice cannot detect the same omitted bullet twice.

Keep broken but loadable mappings out of the loader. At creation require usable rated extraction and the data the existing mapping reads. Missing profile, design or triage, a checklist shadowing rated extraction, missing target checklist, detail, description or rating and a criteria copy without a source must not cause null assertions, firstWhere errors or an empty release. Keep earlier existing submission and record checks, including proposal.triage_missing. Use normal encoding of finished children for remaining required fields, ownership, design references, actual ratings and section shapes. Do not require equal scale names. A scope longer than workflow.summaryMaxScalarLength in Unicode scalar values fails on that bullet before copying. Use the diagnostics in Design#changes. No truncation, changed grammar or partial publication.

Core checks the target against allowedChildren and resolveKind. Require nonempty valid drafts. Allocate one ID per draft with the resolved prefix excluding stored IDs, reserved missing IDs and those just allocated. Supply format, id, kind, initial status, parent and history. The creation event uses createAction, to, person, agent including null, CLI channel and the same at in current order. Encode with the runner's codec and hash those bytes. The shipped seal writes optional sourceAuthor with person and optional agent, then at, then children in order with id followed by digest. Preserve field and JSON order, not just map equality.

Before GuardedPublish can write, read back the new event on the candidate. Check the key, actor, creator, time, count, IDs, order and digests against the staged inputs. Run the same derivation and core assembly on the candidate with the recorded actor, time and fixed IDs. Compare all initial child bytes and hashes in order. A trigger changing a copied section must not leave an unrecoverable prefix. Bound this extra work to this batch. Keep the existing candidate graph validation with the new children. It still checks history, locks and the resulting graph. Pass the original checked batch to the existing writer.

### [state] Repair is the third reader

Keep GuardedView.releaseIndex and GuardedPublish.generatedChildren. At release.dart:473 use the binding for graph.kindOf(rootId), preserving the injected missing-generation case. In reconstructPendingRelease call the same derive and core assembly with the sealed parent, replay creator, original event person and agent, receipt at and recorded IDs. No new IDs, Git, approval or live transition checks. Keep the distinction between absent or failed derivation, count mismatch and digest mismatch. Compare the source count before pairing IDs. Preserve the first encoding and independent verification encoding, including failure and original cause at either site. Compare all initial digests, even for present siblings, then return only missing children. Never compare an advanced sibling's current bytes to its initial digest or replace it.

Keep release.source_drift after a failed derivation, count or digest comparison only. Compare the first PinnedWorkflowSources on this replay with loaded ordered names and hashes. No hint on an empty side. Matching bytes win despite drift. Preserve release.derivation_failed, release.count_mismatch and release.digest_mismatch with actor, time and repair advice.

Do not change findReleaseReceipt, releasedChildIdsOf or indexReleaseReceipts semantics. First map wins. A non-list gives no loose IDs, an empty list gives an empty list. Preserve duplicate string IDs and those with bad digests in loose order. Strict indexing stops on a bad header or malformed entry. Earlier ownership claims survive a bad tail, but that parent contributes no missing reservations or wrong-parent checks. A duplicate reports and continues. Only completed lists contribute missing IDs to reservedMissingIds. Keep cross-owner checks and pending errors with an empty missing list. New seal verification must not turn repair-only errors into global graph failures.

Keep single-lock repair and split-snapshot reacquisition, reread and replan as today. Preflight eligible repairs together, refresh the graph, index and reservations, then prepare the requested write. A prior repair can commit even if the request fails. No new receipt, parent change or children for the refused request. Preflight the replacement and ordered creates before replacing the parent conditionally. Create in order. Stop on the first uncertain acknowledgement. No rollback or blind retry. Keep layout, path budgets, case folding, index ownership, partial and index-only failures. No repair on reads, maintenance or preview. Migration still refuses pending rows.

### [changes] Owner decisions for custom users

These are proposals, not approvals. Incomplete generation mappings keep main's load boundary. Two exceptions to old configurations opening concern ownership and invalid intermediate patches, not missing generation inputs.

1. A store whose workflow uses one of the four fields without its owner stops opening until its author acts. For example, a rated section with maxWork: 1 and modules: [] now fails with modules.unknown_field at the key. Select default in the base workflow to retain the behavior. If a key is unused, remove it and any patches targeting it. Removing a bound can relax validation. Do not remove generation settings from a workflow that needs old receipt evidence or repair. Resolve conflicts with other registrations before selecting default. Another selected module can now own these formerly core names under its own rules, without shipped bounds or production. Two owners fail with modules.duplicate_owner. Use one. Omission of modules in v1 still works.
2. An invalid intermediate operation can now stop a workflow that loads today. An obsolete format with minWork: true, set to false then removed as a whole, passes main's old scalar type comparison. A typed module scalar rejects the set with modules.type at team.yaml:4, operation 0 in the probe, even though the format disappears. Delete the dead edit. The same applies to invalid intermediate edits later overwritten or removed, including attempts to edit inside a malformed leaf. Use a valid value at each operation. No patch metadata or special case.
3. Normal module set can introduce an omitted scalar or replace a wrong scalar including null, not a list or map. The last valid edit wins. append and remove on the leaves give modules.immutable. Low-level callers without the fragment index still get ordinary scalar rules. A newly effective patch can impose limits on old records, or add both target keys and require receipts, prevent manual creation and make old histories fail. Review layers before upgrading. Remove unwanted sets or restore compatible values. A valid existing bound could already be loosened by same-type set. No relaxation of the minimum of one or skipped mapping checks.
4. A custom participating transition that also writes the owned evidence now refuses instead of overwriting it. Remove the competing declaration or output. For a transition already inside the set without a map, main's destination-only writer could attempt generation that exact replay did not require. Use a proper entry edge. Do not depend on accidental evidence insertion. Existing histories still use the same replay predicate. Removing generation still leaves undeclared extra evidence invalid. Unbound name isolation waits for III.B.
5. Incomplete production and overlong scopes get a located error rather than cli.internal_error or an empty batch. Correct the mapping, shorten the scope or use a compatible summary limit. A producer with inconsistent drafts or seal, a trigger changing an input used in reconstruction or a nondeterministic codec can now fail before writing. Make generation inputs stable and encoding deterministic. Under store.write_uncertain change only `Release child write` to `Child write` at guarded_commit.dart:1319. Keep ID and advice.
6. Dart src users lose the four KindSpec named constructor arguments and getters, including through src/workflow.dart. No dandori.dart export is removed. Supply the scoped entries under default, with a matching unique formatId for configured versions, selected module and matching registry. Copy both extension maps and the internal registration when rebuilding. Do not use stale paths or rely on null as omission. Reject supplied values with no matching format or ambiguous mapping, not unrelated formats with no settings. Direct codec hosts need the matching bound or fallback registry for standalone validation. A custom DocumentCodec must carry its validation as today. Declared extension readers can now see these values instead of null. Other modules need a declared dependency. Internal users of deriveGeneratedChildren migrate to the bound producer and shared assembly. No compatibility alias.

Evidence before implementation. In an archived d6dfad4 scratch copy, compare the real loader with the same loader using two equivalent patchable int fragments under alternate names and the proposed positive ordered bounds. The chapter fixture has a rated list. Cross selected versus absent owner, lower bound absent/null/true/0/1/2/list, upper absent/1/2/3 and no set or sets to 1, true then 1, null, 2, 0 or list. Of 392 pairs, 33 loaded both ways and 307 failed both ways. All 31 lost loads lacked an owner, 3 upper only, 8 lower only and 20 both. The 21 gains were 7 each for missing, null and true lower bounds. For each, set to 1 with any of the four upper choices or 2 with absent, 2 or 3. None loosened a valid check. The discarded-format probe was separate.

On a created and submitted chapter under modules: [] and maxWork: 1, selecting default and separately removing the key both preserved check JSON, encoded bytes, revision and replay. Removing the dead set also matched on that store with both the baseline and fragment model. These are main and model results, not a candidate run. Repeat with the real keys after implementation.

Diagnostic inventory. No new codes. Keep workflow.invalid for CLI configuration errors. Nested modules.type or modules.unknown_field can now point at the scalar or operation before section validation. Use modules.invalid_value for semantic failures with the owning path and offending setting, including the target format for a missing section source. Keep useful existing reasons. Cross-format errors now follow composition and can follow step errors, still before providers. Duplicate owners and immutable operations use the existing codes above. Keep the existing last-patch attribution limitation. Do not pin which of multiple unrelated faults wins.

Use workflow.conflicting_output for competing production evidence, keeping earlier workflow.prepare_event_field, workflow.protected_output and undeclared output checks. Keep evidence.fields for replay key mismatches. Use record.format at the parent and resolved rated section for overflow, with the one-based bullet number in the reason. For missing inputs or invalid drafts use record.format at the parent and offending source section or setting, preserve a structured validator Diagnostic when available. Use record.format at the parent and bound key for thrown production failures or inconsistent seals. Include the owner and actionable cause. Keep normal graph and recovery diagnostics. No prose assertions in new tests.

### [locks] Exact permission requested with acceptance

The finished stories have no approve-test or upgrade-lock edge. Record permission here only. Do not alter their records, lock digests or seals. The search across test Dart sources found only YAML uses of the moved settings in planning_proposal_test.dart:125-140. No direct deriveGeneratedChildren call. Keep support/seam_proposal_boundary.dart and support/seam_proposal_recovery.dart unchanged. Preserve both injected encoder failures and graph.kindOf override. Do not change the older seam_import_test.dart or core path inventory.

The two counting helpers reuse a Workflow but rebuild the registry with a replacement module. Carrying executable callbacks on exported Workflow instead would change that contract and bypass selection by the replacement registry. Request one inserted named argument in each copy when the registration lands. No assertion changes. Under test/, these are the exact old and new lines at d6dfad4:

```diff
support/seam_lock_counts.dart:93 (s-69818107)
       internalWorkflowValidators: m.internalWorkflowValidators,
+      internalFormatPolicy: m.internalFormatPolicy,
support/seam_proposal_counts.dart:42 (s-661aab8b)
             internalWorkflowValidators: m.internalWorkflowValidators,
+            internalFormatPolicy: m.internalFormatPolicy,
seam_review_imports_test.dart:45,104,119 (s-29ebb1c9), last task only
-  ('src/engine.dart', _triage),
-  'src/engine.dart': "import 'release.dart'; export 'triage.dart'; import 'guarded_commit.dart';",
+  'src/engine.dart': "import 'release.dart'; import 'guarded_commit.dart';",
-  test('core uses exactly the eight remaining direct exceptions', () {
+  test('core uses exactly the seven remaining direct exceptions', () {
```

Keep the independent fixture, equality in both directions and the stale discovery example at :138-144. It still exercises a surviving edge. The exact seven are core/checks, discovery, engine, graph and guarded_commit to release, codec to triage and release to triage. No other grant, new neutral library or route through a host or bundle. The engine's last direct triage use is the count at :4461. Remove it with that import, not earlier.

### [later] What III.B must recheck after merge

Plan III.B separately on its merged base. No hooks here for future renderers, problem types, graph ordering or repair ownership. In III.A replace the removed property tests with binding presence, not a rewrite of their behavior. The remaining couplings are deliberate:

- graph.dart:688-747 still validates parents and sorts before DFS. engine.dart:1742 still refuses manual creation. core/checks.dart:935 and discovery.dart:1182-1195 still read receipt IDs. The latter's later receipt read is on non-generating formats. Recheck deletion then, not now.
- engine.dart:574,869,979 and core/checks.dart:1454-1460,1542,1615 still know pending output and slot reservations on show and next. Recheck discovery.dart:557, prime.dart:64-68,130-137 isolation of release.digest_mismatch, release.pending and graph.missing_released_child, and code_review.dart:3579-3603,3659,3786 for generatedChildren, including absent versus empty. Revisit seam_review_fixes_test.dart's slot expectations.
- release.dart still indexes claims, inspects, diagnoses drift and reconstructs. guarded_commit.dart still understands pending roots, repair eligibility, migration and release diagnostics. Recheck unbound release and releasePending used for unrelated data, partial claims, advanced siblings, same-store and split repair, recovery helper edits and both versions' interrupted stores. Remove the five release imports and the then unreachable release to triage exception. Only codec to triage should remain. Recheck both import inventories.

Known limits stay separate. A block from fixing can re-enter and fail evidence.fields with an existing receipt. Do not enshrine that refusal in a test. Keep first-map lookup. Do not fix allKindSpecs globally, Dart fallback ordering, earlier gated alternatives or graph_eval.dart:139 matching restore before a later fixed edge. Leave unrelated gate replay ambiguity, damaged pinned changedLines, shallow provider and handler copies and approval.dart:389 list identity alone. Keep today's guidance gaps around later usable steps, dependencies, negated actors, locks, closing children and all-closed hints. No changes to approval vocabulary, quoting, review packet omissions or patch location attribution.

### [limits] Size and order

Estimate four tasks in two story groups, two changed capabilities (format settings and publication), no new spec or generated code. Group one moves bounds and their consumers, then the generation pair and bound target and evidence rule with existing production still working. Group two extracts shared draft and seal production with repair, then replaces engine counting and publication, verifies candidates and shrinks the import guard. Keep the direct count until its final replacement. Do not create a second derivation. Each locked suite must pass with its own task and its predecessors. CI skips it only while that task is open. Finish the first story before the next code lands.

Whole branch estimate, decimal KB including deletions. Code 92, tests 116, docs 14, records 192 including review history, epic, stories, tasks and index. Total 414 KB. This uses 23 KB code and 29 KB tests per unit, two stories at 23-35 KB and about 18 KB in task records, with room for a fresh plan and reviews. Part II B measured 344 KB for four tasks and C.ii 377 KB for three. No prior plan history here. Budget about 158k review tokens at bytes divided by three plus 20k context. Stop at 621 KB or 237k estimated review tokens, whichever comes first. Recount before locking and at each story. Stop for the owner at half again the estimate or before exceeding 40 tasks, 8 groups, 3 capabilities, 1 MB or 250k tokens. Revisit a split, not an automatic waiver.

### [verification] Proof before merge

Before implementation capture deterministic parent and child bytes, histories, locks, revisions, names and ordered command JSON from main. Use fixed IDs, actors, policy bytes and one injected clock per case. Compare key order at each level, types, omissions, paths, codes and non-prose values. Keep existing seam captures. Check masked repair commands, plain suffixes, source ownership, absence of default policy in core and public or callback types, and unchanged workflow, schema and skill bytes by hand. Check that the shipped implementation compares drafts to the source independently and that no second derivation or new repair scheme hides behind an allowed import.

Exercise format settings through sync, async, disk, setup and direct Dart hosts. Cover omission, empty selection, alternate and duplicate owners, per-version overrides including the global version, missing, null, wrong types, blank kind, pair, range, unmapped section and patch cases above. Verify local invalid configuration precedes provider invocation. Test bounds alone, renamed sections and prefixes, create, replace, import where enabled, decode, encode, triage and two interleaved workflows. Include seam_selection, seam_scoped_schema, disk_module_settings, seam_module_inputs, seam_section, seam_binding, seam_lock and seam_proposal callers. Repeat the generated comparison and store fixes against the built candidate. Explain differences by cause.

Exercise direct pass and owner acceptance with one and three bullets, waiting at equality, denial, preview, stale subject or changed view, restore, self-loop, custom target and key, and later code approval. Compare check, list, show, next and prime. Cover overlapping declarations, check and trigger output, missing and extra event keys, trigger-edited inputs, faulty producer count or order, reserved-field overwrite, retained or mutated maps, bad seal entries, time, creator or digest, thrown callbacks and a custom parser. Test the shipped mapping against independently expected tasks. No publication on failure. Include planning_proposal, planning_release, approval_owner, ownerless_root, seam_approval_recheck, semantics_replay, seam_review_history and both import guards.

Test incomplete setups that still load with an ordinary entry edge if proposal checks would stop earlier. Exercise missing sources and destinations, shadowed extraction, criteria with only a default, required fields and incompatible ratings. Verify 240 Unicode scalar values including a non-BMP character and 241 in bullet two, then a renamed rated section and changed limit. Check the parent location and field and unchanged store, not wording.

Freeze self-contained interrupted fixtures from a5f2bab and d6dfad4, then cut III.A writes at the same boundaries. For both release routes, stop before and after the parent, each child and each repair create, including lost acknowledgements. Reopen with III.A. Compare initial bytes, ordered IDs and paths against the uninterrupted writer, read-only pending output, repair order, present advanced siblings and idempotence. Also reopen candidate prefixes on main with the same shipped policy. Check duplicate and malformed tails, wrong parent, edited root, reordered pins, matching and mismatched digests, reserved ID retry, concurrent repair, both layouts, path collisions, preflight and index faults. Reuse planning_recovery, release_recovery_extra, guard_prefix, guard_scope, guard_digest, guard_staged, guard_story2_fixes, guard_direct, guard_writer_session and readable child, preview, evidence, wire, path and index suites.

Outside tests export the tracked main .dandori at the comparison SHA. Run mise run compare-replay -- BASE BASE ABSOLUTE_STORE --json and then BASE CANDIDATE on that same frozen inventory. Report SHAs, inventory digest, record and nonempty prefix counts and differences. Re-export if main moves. Require policy, path and blob identity, mapped states, positions, actors, locks, grants, pins, diagnostics and final history, revision and seal agreement. The receipt is in history, not another state. Fail missing, duplicate or unmapped rows. The tool uses nearest owner for standalone replay and groups graph diagnostics by location. Separately compare full graph order, parent and child lists, ordered diagnostics and claims on fixtures. Run mise run cli -- check on the integrated store.

Use only test fixtures and shipped executable inputs in tests. No real plans, prose matches or new source-text tests. Prefer memory. For OS coverage use isolated temporary directories, absolute paths and explicit child working directories and environments. Wait for barriers, acknowledgements, process exit and handle closure. No sleeps, timing assertions or retries. Use fake deadlines and generous outer hang guards. Run the gaming check before dependency work, analysis, targeted mise tests or generated comparisons. Full suites only on Windows, macOS and Linux CI.

## Acceptance

- The selected module owns the four settings, ordered drafts, receipt and live and replay predicate. Core has no corresponding named settings, rating count or event exception. The exact guard has seven pairs.
- For equal shipped inputs the same records, paths, history, locks, digests and ordered JSON result. Old replay has no unexplained differences. No migration or resealing is required.
- Incomplete mappings still load. Creation errors identify the parent and field and leave the requested parent and children untouched. Custom differences are limited to Design#changes.
- Interrupted main and candidate releases recover only the missing children with the original IDs and bytes. A second writer cannot silently duplicate or overwrite them. Reads and previews do not repair.
- The comparison, fixture checks, integrated CLI check and three-platform CI pass. Review confirms the stated scope, locked edits and remaining III.B couplings.

## Open questions

None.

## Notes

None.
