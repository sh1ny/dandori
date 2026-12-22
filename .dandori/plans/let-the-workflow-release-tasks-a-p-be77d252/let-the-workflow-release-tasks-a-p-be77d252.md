---
format: 3
id: "p-be77d2526b9b2fd593a2aa65761cce6c"
kind: "plan"
status: "review"
summary: "Let the workflow release tasks and the store repair interrupted writes"
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:49:58Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:50:09Z","cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"d5537af5ab458d715bd648ccb79ff64d63e5c6289c6c14309b81d61e09d60af2","structure":"b5fb58df1f5eb26a450cf17be558707ecf0bdae18a67e7a130c394611b74c501","Why":"6c884064737e842aca75f0c25b654dfbcf51bd3721912b9b4f014a7e4b458766","What":"ea756e4296e5651c7f1ae34dfc86435c1f81f69064495d0281c2605335f8c156","Risk":"73769b663208df5fd4040d0a18de81f717685a8777bb173e89ee96d901ab58ca","Plan":"75b39af9c1d18e248419d236cc48ab5a6e79dc17647e70ab2d1c2bdcce1dcda6","Design":"385f1f93d79457aa02c296d805821a3ef9a05872e0f4bb47aa3e8c36a1d798c6","Acceptance":"e0bae4da5ec4980560a14099fde13e47cab83f6cb20e92eff2f4bcbc141ccf38","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"616d23e23c68a42903ae68c1dd9787b7134e11be9c43248a654ddacc487de4a9"}
---
# Let the workflow release tasks and the store repair interrupted writes

## Why

If Dandori stops after writing a quick change and its first task, the next writer must create the remaining tasks with the original IDs. Today even the graph reader needs to know what a quick change puts in history. A workflow that uses the same field name for unrelated evidence can have its records treated as instructions to repair the store.

## What

Delivery 13-III separates two decisions. The selected workflow decides when a transition creates children, what their initial records contain and what the event proves. The guarded writer replaces one existing record first and creates its children in order. It can finish that write after a restart. Keep today's quick changes, command output and stores compatible. No migration.

Defend against process death between writes, two agents on one PC within today's store lock, commands out of order, bad workflow configuration and mistakes by trusted module authors. Exclude malicious modules, deliberate forgery, a hostile local user, hand edits beyond today's check coverage, several machines writing one store and disk failure.

Do not build part II, change triage or section grammars, change approvals, add attested confirmation, implement story delivery, extend external plugins or design more kinds of batch. No new journal, lock, background repair, retry scheme or configuration switch. Default policy belongs in workflow data, skills and modules. Check that rule in plan review, code review and at the PR gate.

## Risk

Users: Owners reopening old checkouts, agents acting on JSON, workflow authors and applications running different workflows together.
Threats: A partial write can lose a child, create it twice, overwrite a sibling or let the parent finish early. A stale approval can publish under different rules. A misplaced evidence key can invalidate old histories.
Scale: One parent and one to three tasks per shipped release. A store can have many incomplete parents. Every read must work without repair. Each locked view needs at most one claims index.
Good enough: High risk. Preserve IDs for recovery, bytes for equal inputs, paths, locks, seals, digests, event order and the exact missing set. Never infer success from a failed acknowledgement. Keep unrelated work available under today's isolation rules.

## Plan

Review against the pins below. Merge I then II before the recheck. Do not break this plan down, write failing tests or build before that gate. Ask the owner to accept only a passing, rechecked revision. Review the breakdown and formatted failing tests before locking. Opus 5.6 reviews this plan and a fresh Opus 5.6 worker builds it. Astra reviews the code. Limit design to two rounds and code to three. From round two check fixes and their effects. Take remaining blockers, new machinery and scope changes to the owner. Only the owner accepts or merges. Plan 14 follows III, then plan 3.

## Design

### [triage] Where a mistake matters

components: yes | lib/src/engine.dart:3062 | Fast writes, previews and confirmed writes must stage the same operation.
state: yes | lib/src/integrity.dart:539 | A misplaced key breaks replay before the first repair.
concurrency: yes | lib/src/guarded_commit.dart:1810 | Another writer may complete a repair before the publication lock returns.
boundary: yes | lib/src/store.dart:1450 | The store must allocate the same filenames during preflight and creation.
volume: yes | lib/src/release.dart:254 | Scanning all histories for each pending parent multiplies work.
harm: yes | lib/src/checks.dart:775 | One completed sibling can hide a missing task at submission.

### [context] Finding coverage

Locations below refer to main a5f2bab38f873d0031cc4e2d67294e50e106622f under lib/src. The audit used 93b0a02. Part I is p-d0bf49b2 at 9278f0e9479c179ab0746441a697487e6531d2d4, PR 19. Part II is p-fc48af45 at ec23113e6499ec69e062771b1548995f54279732, PR 21. Neither branch is part of this baseline.

C1 covers engine.dart:3062, 3645, 3811 and 4290. C2 covers release.dart:104-229 and the second use of the same derivation at 604. C3 covers integrity.dart:539 and engine.dart:4247. C4 includes graph.dart:547 before tree order, engine.dart:534, 817, 923 and 1630, prime.dart:61, guarded_commit.dart:581, 915, 1115 and 1299. Keep the write and repair algorithm. Move the receipt interpretation, ownership rules, diagnostics and presentation. Also cover checks.dart:775 and discovery.dart:833. Otherwise completion and breakdown advice would still read the receipt directly.

C5 and the rest of A11 cover workflow.dart:575-578 and 620-623, workflow_loader.dart:2082-2127, 2208-2246 and both format copies. Include generatedChildFormat, omitted in A11, because it selects the exact child schema. codec.dart:1232 and triage.dart:433 consume the same limits without generating children. Keep those bounds effective. The code review step's release destination belongs to II. code_review.dart:3533 and 3732 still need the ordered IDs for generatedChildren, not the destination. Keep this dependency within shipped policy. No finding needs a new external action or a rename of persisted fields.

### [decisions] Bind by format

Keep release.dart at its path as shipped policy. Register it from modules/default/shipped_modules.dart through the same selected module contract as other hosts. Use the existing default ID, historical v1 omission profile and explicit empty selection. Bind by resolved kind and format, never a command, module ID test, field spelling in history or the primary format of a kind. No selection by patch. No bundled YAML, schema, skill or policy source byte changes.

Use I's format declarations for minWork, maxWork, generatedChildKind and generatedChildFormat. Remove the four core fields, constructor and copy arguments, loader keys and special validation. Keep v1 paths, scalar types, presence rules and patch precedence. Resolve after patches in sync, async and setup before providers. Check positive ordered limits on a rated section, the generation pair, allowed child and exact format, the single rated source and rating scale, source design profile and triage block, child description, rating, checklist and detail destinations. Each section needs a source or default. Check criteria on the parent when copied. Reject incomplete mappings with a located Diagnostic rather than a null assertion at release. Preserve existing loader diagnostics and order for existing checks.

Bounds alone do not enable generation. Bind the limits to that section through the selected format's validation, including create, replace, import, decode and encode. Use I's section validation path. Bind a private per-section validator at format compilation that closes over the limits and calls parseRatedBulletList with them instead of calling it twice. Keep the grammar's minimum of one when no limits apply. Let evaluateItemTriage consume the same validated bullets or call the same bound parser. No key lookup in codec or triage. Leave the grammar, ranking, shape aliases, profiles and codec's existing triage dependency to E1/E3. If merged I cannot specialize the existing validator, III adds the private bound function slot to the compiled section, not another public shape owner.

### [modules] One operation on an existing parent

Add the neutral contract in core/modules.dart and export it through lib/dandori.dart. Public additions are WorkflowModule.childBatch, optional and null by default, and ModuleChildBatch with constructor fields bind, evidenceKey, pendingKey, describePending and issue. Its bind callback consumes the merged immutable format view and returns null for an unused format or a ModuleChildBinding with constructor fields requiresEvidence, derive, seal, inspect and validateParent. Use named Dart records for the following inputs and results, not more exported classes. No new CLI, YAML names or Store methods.

- bind closes over immutable resolved section mappings, target kind and format, and the module's compiled settings. Reuse I and II's read-only views. Include the target kind and format in the binding result as ModuleChildBinding.kind and ModuleChildBinding.format. Resolve and check the allowed target independently in core. Keep parsed design blocks and triage computation in the existing helpers. Factor their pure inputs away from DocumentCodec where needed. Never hand a callback a codec, mutable graph, registry, ID generator, store, clock or provider. Share the same shipped functions for all entry points.
- requiresEvidence takes the actual from and to statuses. derive takes the parent item, creator pair, actor and timestamp. It returns ordered child drafts with kind, format, title, sections and fields other than id, parent and history. Core supplies those three fields, using the bound creation action, initial status, actor, CLI channel and time. seal takes creator, timestamp and ordered entries of id and digest. It returns the structured event value. inspect takes the item and returns no receipt or the event position, creation time for the children, ordered entries and diagnostics. Core obtains the actor from that event. Keep the distinction between no receipt and a malformed receipt. validateParent takes the item, actual child IDs and inspected claims and returns ordered graph diagnostics.
- issue translates generic failure cases into the owner's Diagnostic or ordered diagnostics. Supply case, parent ID, affected IDs, location and relevant expected and actual values, plus the owner's read-only replay projection and loaded sources for reconstruction failures. Use enum ModuleBatchIssue with values manualCreate, incomplete, duplicate, wrongParent, editedParent, pendingMigration, derivation, count and digest. describePending takes command and ordered rows of root and missing IDs and returns the declared JSON value and plain suffix. Neither callback can change eligibility, graph order or permissions. Use the existing Diagnostic failure convention throughout. Exceptions, invalid outputs and unsupported registrations fail closed with owner and location, never silent omission.

Keep this one operation narrow. A bound format owns its children exclusively. It cannot update a sibling, choose a path, supply a revision, schedule another batch or run I/O. Core stores a private immutable binding per format and a private claims index per graph. Allow only one active batch producer per workflow for these shared output slots. Reject competing owners, bad references, invalid names and slot conflicts at load. Do not reserve inactive names. Keep different runners independent. The names above are the complete public additions. Use existing types and named records for callback data. No new selectable module ID.

### [interactions] From transition to publication

The default binding declares release as structured event evidence on edges entering canHaveChildrenIn from outside it. Use requiresEvidence for both the live edge and replay's exact key set, including resolved restore targets. Keep the approval channel test separate. Do not make release a command argument or a required field of every pass. Reject collisions on bound transitions with core, approval, required, optional, bootstrap and other producer fields. Reject attempted writes by a check or trigger before merging maps. Place the receipt after ordinary optional evidence and before lock computation as at engine.dart:4247. No literal key exception in core. An unbound workflow may use release as ordinary declared evidence.

Preserve the live guard against a second receipt. Release on direct pass below the pinned minimum or on confirmed owner acceptance, never on a pass waiting for acceptance, a self-loop or a resume with a receipt. Do not synthesize missing evidence on re-entry. If an edge requires evidence and the parent already has a receipt, refuse before publication as candidate replay requires. Do not change old replay to accept that edge without evidence. In particular test fixing to blocked, which enters the child-bearing statuses again in default.yaml:1032. This plan does not redesign the transition table.

Replace _prepareReleaseIfNeeded at all three call sites. Use the same selected edge, pre-transition parent, replay creator, actor and command timestamp as today. For staged work keep external checks, prompts and providers outside the lock. Preview validates without repair or publication. After confirmation recheck the subject, actor, revision, configuration and snapshot as today. Build the final batch on the fresh view. Do not publish preview IDs or reuse stale drafts.

The shipped derive function uses rated scopes in source order. Copy each scope unchanged into title, summary and description, copy the rating, required design references and detail lines in profile order, triage block body and criteria. Preserve section precedence and defaults, empty dependencies and assignee fallback through root assignee, owner and releasing person. Use the configured target, currently task format 3, not the current create format. Never truncate a scope to fit a summary. Encoding failure leaves no new receipt or children.

Core allocates unique IDs with the target prefix, excluding existing records, reserved missing IDs and earlier drafts. Freeze outputs before the next callback. Reject empty, invalid or misparented output. Encode each child with the runner's codec and hash its canonical bytes. The shipped seal returns optional sourceAuthor with person and optional agent, at and ordered children with id and digest, in today's order. Stage the parent and children together. Before writing, inspect the candidate receipt, require the new event and exact ordered IDs, time and digests, and run the recovery derivation against the sealed candidate with those IDs. Compare all initial bytes. This catches a bad seal or a producer that reads data changed by the transition. Bound this extra work to the new batch. Validate the candidate graph and existing lock and revision checks before publication.

### [state] Claims, reads and recovery

Use the first map receipt as release.dart:71 does. Keep the ordered ID projection at :87 distinct from strict repair validation at :254. Before DFS, in sorted parent order, run validateParent. Require a receipt in child-bearing status or with actual children. Reject unlisted children. Sort present children by receipt position with the old ID fallback. Never insert missing rows into the graph. Finalize the claims index in graph order, including partial claims, duplicate IDs within and across parents, wrong parents, missing IDs and errors in today's order. Do not turn a repair-only error into a global graph error. A present child may have advanced. Never compare its current bytes with the initial digest or replace it.

Use the binding for manual create refusal before the parent-status check, for suppressing manual breakdown hints and for the missing-child check before ordinary parentChildrenComplete checks. Keep graph.generated_children_only and graph.missing_released_child. Use the module's ordered ID projection for code acceptance, its prompt and offline report comparison. Preserve the difference between absent and empty. Keep prime's isolation limited to a present item's batch diagnostics corresponding to release.digest_mismatch, release.pending and graph.missing_released_child. Mark those diagnostics at their source rather than matching strings globally. An unrelated module's error must not disappear.

For check and list append releasePending after counts or items. Return rows with root and missing in graph and receipt order, including errors with an empty missing list. For show append only that parent's missing ID list at the end. Omit the key when not pending. Keep the original three plain renderings in the shipped module. Use the same output ownership and JSON validation as I, reserving pendingKey also against show descriptions. Render once per command, not per item. No new ModuleTarget values. Preserve next, waiting, session, restricted actions, warnings and failure envelopes. No repair on reads, maintenance or dry run. Migration still refuses pending rows.

In guarded_commit.dart replace ReleaseIndex and generatedChildren with neutral claims and ordered creates. Keep blockedDiagnosticsFor, global prefix resolution including missing IDs, dependency checks, isolated edited roots and import exclusions. Block affected roots, their children and claimants as today. Validate eligible repairs together, falling back to per-parent validation on failure. Preserve unrelated warnings and the existing ordering of repair before the requested mutation, even when that mutation later refuses.

Reconstruct from the sealed parent, original event person and agent, receipt at, replay creator and all recorded IDs in order. Use loaded generation rules. Recreate every initial child and compare every digest, including siblings already present, before returning only the missing subset. Keep release.invalid_receipt, duplicate_id, wrong_parent, edited_root, derivation_failed, count_mismatch and digest_mismatch under the same prefix. Append release.source_drift only at today's failed derivation, count or digest sites when pinned and loaded sources differ. Compare ordered names and hashes from II, not private replay keys. Drift alone does not veto a matching reconstruction. Never consult Git or approvals in recovery.

### [collision] Direct repair and new children

Part I's collision is in the existing writer, not a second repair command. In single-store mode repair under the lock. With separate snapshots reacquire the publication lock, reread and replan as at guarded_commit.dart:1810. Retain the one repair attempt, configuration checks, index ownership and post-repair graph rebuild. Discard stale plans. If a staged command returns to changed records, refuse, do not repair behind the prompt.

Preflight all eligible missing children together in exact write order before the first repair create. Then use the refreshed rows and remaining reservations for the requested write. Preflight replacement and the whole new create list before writing its parent. Keep the existing PreflightSnapshot contract where available. Never concatenate the operations into one transaction. A repaired ID and filename are occupied even if the command now fails. Use store.dart:1450 and create's same allocator, inherited legacy or readable layout, actual root directory, case-folded reservations, stem extension and platform budgets. Never derive filenames from the receipt, rename siblings or bypass preflight in direct repair.

Write the revision-conditional parent first, then children in order. Stop on the first uncertain write with store.write_uncertain. Reopen to learn which rows exist. No rollback or blind retry. Keep today's index refresh points and failure codes, including committed repairs before a refusal, partial repair, lost acknowledgement and index-only failure. Preserve user-owned index refusal, comparison exclusions and the migration guard.

### [recheck] Recheck after parts I and II merge

Record merged main SHA, exact paths, results and revised size through the CLI before breakdown, failing tests or build. If only names move, map them here. If behavior, prerequisites or size change, stop for revised review and owner decision. Do not work around a missing registration with a core default.

- Present on main: the call sites above, GuardedCommitSession, PreflightSnapshot, MarkdownStore, default.yaml change-v1, planning_proposal, planning_release, planning_recovery, release_recovery_extra, guard_prefix, guard_scope, guard_digest, guard_staged, guard_story2_fixes, readable_children, readable_wire, readable_evidence, readable_preview, readable_index_faults and readable_unsafe_entries. Test names mean test/*_test.dart. Re-trace all three staging paths, exact evidence, issue order, ownership, path and index behavior. If the writer moved, use its actual locked publication and repair points.
- Present at I: core/modules.dart WorkflowModule, ModuleWorkflowView.extension, ModuleCheck, ModuleDescription and ModuleTarget, core/checks.dart InternalWorkflowModule and RegisteredCheck, modules/default/shipped_modules.dart, selection, copies and approval fencing. Check seam_selection, seam_registration, seam_contract, seam_binding, seam_guard and seam_review_fixes. Reuse landed immutable contexts and diagnostics. Do not depend on the internal subclass surviving.
- Promised by I: t-990d2dbe and t-f08d348d separate hosts and resources. t-1bc3506a and t-bdaa4129 bind section validation. t-7bb777bc, t-22f61cdb and t-7a910d58 move cycles and review. t-6afb2baa, t-f0413827, t-ae6e49dc and t-cf80709f bind slots, hints and prime. Verify workflow_loader.dart, workflow_patches.dart, workflow.dart, configuration.dart, codec.dart, discovery.dart and prime.dart against seam_section, seam_review, seam_guidance and seam_output. At the pin t-597d8bd4 is done but WorkflowModule exposes only workflowFields for schema. II requires all six scopes from I, including format access by enclosing identity and patch metadata. No separate scope task appears in the pinned task tree. Verify the actual merge, not the task title.
- Planned only in II: bound dependencies, immutable scoped values, proposal sources, generatedChildren consumption, role and lock changes, graph invariants, approval recheck and final guidance. Verify the actual tests and captures for policy, locks, roles and approval with planning_manifest, planning_grant and semantics_replay. Use the landed projection and guard. II does not promise pre-DFS ordering, conditional batch evidence, a section count adapter or check/list suffixes. III supplies them. The post-graph invariant alone is too late. No additional II feature is required.
- Present at I: seam_import and test/support/seam_core_paths.json. II promises an exact companion guard. Its maximum core exceptions are core/checks, discovery, engine, graph and guarded_commit to release, and codec, engine and release to triage. Inventory real resolved edges after both merges and drop stale ones. After III only codec to triage may remain reachable. release to triage and code_review to release are shipped-only. Forbid reaching release, review, code_review, comparison_scope, test_lock, modules/default, hosts or bundle, including conditional, package, export and part paths. Verify callback types including static members and enum constants. Keep locked guards intact. If II hard-codes an exact set in a locked test, require a planner correction and owner grant before changing it. Prefer a reviewed shrinking data list. Never add an exception to make the test pass.
- Present at I: seam_prefix, seam_comparison, test/support/seam_6915c8f.json. t-d6b8e1fd and t-34d4de5a owe the working tool/compare_workflow_replay.dart, mise invocation and integrated proof. II must preserve its state mapping. Verify arguments, adapter coverage and real fixture names. Recapture baseline and JSON on merged main as below. Missing comparison support or unexplained differences block the build.

### [limits] One independently mergeable PR

Estimate 12 tasks in 3 groups, not a breakdown. First capture compatibility and bind format settings. Then separate derivation, evidence and reads. Finally integrate guarded recovery, collision tests and dependency proof. Two changed capabilities, workflow-owned child creation and recoverable publication. No spec files.

Measured patch bytes from 6915c8f to the I pin are 138,706 for lib/src and tool, 83,556 for tests and 222,121 for its plan directory. II's plan alone adds 101,736 patch bytes against a5f2bab. Here release.dart is 24,746 bytes and guarded_commit.dart is 66,454. Both stay in place. The three guard suites for digest, scope and prefixes plus readable_children and the three release and recovery suites total 42,143 source bytes. Count additions and deletions, not rename credit.

Allow 145 KB handwritten including guides and comparison adapters, 85 KB tests and captured fixtures, zero generated and 260 KB planning including review history, children and index. That is 490 KB, about 180,000 review tokens at three bytes per token plus context. The early 80,000 estimate leaves too little room for records. Recount against merged main and at the PR gate. Stop at half again the estimate or a limit of 40 tasks, 8 groups, 3 new capabilities, 1 MB or about 250,000 review tokens. Return a split to the owner if needed.

### [verification] Prove compatibility and isolation

After the recheck and owner acceptance, capture self-contained deterministic fixtures with the unchanged merged runner before implementation. Include a5f2bab-produced interrupted writes as well as merged-main cuts. Fix IDs, actors, timestamps and policy bytes. Compare canonical parent and initial child bytes, histories, hashes, locks, revisions, names and JSON key order at each level, types, non-prose values and omissions. Cover one and three bullets, patched bounds, renamed sections and prefixes, direct and owner paths, denied and stale confirmation, later code acceptance, self-loops, re-entry and old records without receipts. Run check after successful writes. Keep the named suites green.

Exercise explicit empty selection and an unrelated workflow with ordinary release evidence shaped like a receipt. It must not reserve IDs, reorder children, block manual creation or report pending work. Interleave runners. Test bad mappings, patches, event and output collisions, throws, wrong draft count, duplicate IDs, wrong order, inconsistent seal and recovery output. Assert no publication on refusal. Verify no provider starts on a local binding failure.

Interrupt before and after each parent, child and repair write, including lost acknowledgements. Reopen and compare all prefixes, read-only output, repair order, completed siblings and second-run idempotence. Include malformed claims, wrong parent, duplicate owners, source drift with matching and mismatched bytes, edited parent and unrelated writes. Force a reserved ID then a free one, equal short stems, occupied and over-budget paths in both layouts, a concurrent repair before lock reacquisition, a changed view during approval and index faults. Count index builds per view and store calls, not elapsed time.

Outside tests freeze merged main's complete tracked store by ID and blob. Run the read-only comparison on baseline against itself and against the candidate in isolated snapshots with identical inputs. Map all states, including release, proposal, code, cycles and locks. Compare every nonempty history prefix, full graphs, ordered diagnostics, positions, actors, pins, seals, locks, revisions and digests. Report SHAs, inventory digest, counts and differences. Missing, duplicate or unmapped rows fail. Recapture on baseline change. Run CLI check on the integrated store.

Use fixtures and shipped executable inputs only in tests. No real plans, prose matches or source-string tests. Prefer memory, one injected clock per test and event barriers. For real locks and paths use isolated directories, explicit working directories and environments. Await exit and handle closure before cleanup. No sleeps, timing assertions or retries. Only generous outer hang guards. Run the gaming check before dependency work, analysis or targeted mise tests. Full Windows, macOS and Linux suites only on CI. Do not weaken locked tests.

## Acceptance

- A selected workflow alone controls creation, ordering and evidence. The exact dependency guard leaves no core path to release policy. Unrelated evidence named release has no batch effect.
- Quick changes yield identical initial records, paths, receipts, output keys and code acceptance evidence for equal inputs. Existing stores compare with zero unexplained differences and no migration.
- Every interrupted prefix from today's and merged writers recovers only missing children under the same IDs. A second writer cannot duplicate, overwrite or silently skip them. Reads and previews do not repair.
- Invalid bindings and inconsistent module outputs fail before publication. Bad claims block the same affected work, with the same diagnostics, while unrelated work follows existing rules.
- The merged recheck, fixture comparisons, dependency proof, CLI check and three-platform CI pass before merge.

## Open questions

None.

## Notes

The order is part I, part II, this change, confirmation mode, then story delivery. No approval or implementation is part of this submission.
