---
format: 3
id: "p-b231681eeca32feb60a5f7092b291df2"
kind: "plan"
status: "review"
summary: "Move test lock settings, graph checks and waiting priority into the selected workflow while preserving existing locks and comparison proofs."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T21:43:32Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T21:43:51Z","cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"a76bda67eabcc5fdb25e4a4237b661e0f09c7033cb9326b3853a9eb14f1c5c01","structure":"8ceb48a1f8c514160ebbae880a36999699c657910d67adf4da05a077570eb0fa","Why":"e40c65f8861f57a9bb5e038e04ddffbe57a822e6776aa2ac8a9c38c05329e9e2","What":"fabd9a0a64ab3c4cc35160e631b9f16e54ef5cc61fd2e2718c8dc6c3f3d10e5f","Risk":"d3c6020b35db321ee93325324359e1e1beb8791ddf697e1daddd8a08b3654b8a","Plan":"93bae97dbccf1be91b2172c6f9d7f6e1e87acabd2d852db453faead2423021e5","Design":"624834a652911e16117e564f76f9efd0f39dd1a1581ca77e824502bbdf5f3ec7","Acceptance":"f7b32090dca289e83e122f5bb8d561f61d6d97d3cc53643a733bdd947e8c2e77","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"2a92b84be715ae53fc08762131de7ae06dadd5366ed6fdb148c105b1bc68b0f9"}
---
# Let the selected workflow enforce test locks

## Why

A workflow can replace the shipped checks, but the loader still pairs transitions by their names. The graph still inspects every record for a test manifest. Waiting guidance even chooses a lock command before checking whether the parent has live children. Those decisions belong to the workflow that owns the lock.

## What

Delivery 13, part II B, after PR 21. Give the shipped default module sole responsibility for lock settings, pairing, whole-graph validation and the waiting prerequisite. Keep its comparison rules and update the code-review callers in place. A different module can own the same field and check names without inheriting these rules.

Keep the default commands, permissions, JSON keys and order, history, seals, digests, replay, locks and CI selection. No migration, resealing or change to a protected test. No new review feature, approval mode, external plugin, publication, child release or recovery work. Add no hooks for later plans.

## Risk

Users: Workflow authors and Dart hosts, agents following hints, owners approving replacements and projects reopening old stores or choosing CI suites.
Threats: An agent starts too soon, edits a locked file or supplies a stale or malformed report. A bad binding skips a lock. A trusted module author reuses a name, supplies a wrong type or omits a requirement.
Scale: Every format and record, including closed units and old prefixes. Collect claims once per graph validation, not once per item. Add no Git or provider calls.
Good enough: High risk. Refuse bad bindings before providers and invalid evidence before publication. Keep every existing default lock effective. Exclude malicious modules, deliberate record or evidence forgery, hostile local users, hand edits beyond current check coverage and several machines writing one store.

## Plan

Opus 5.6 reviews this plan in at most two rounds. Only the owner accepts, changes scope, passes a limit or merges. After acceptance Astra prepares the breakdown and failing tests. Check coverage against each design block and format before locking. A fresh Opus 5.6 worker builds. Astra reviews code in at most three rounds. Later rounds check fixes and their effects. Take remaining blockers to the owner. Check the golden rule at plan review, code review and the PR gate. No default name, shape or decision in core or the public module contracts and callback types.

## Design

### [triage] Where a mistake matters

components: yes | lib/src/core/checks.dart:245 | The compiler, graph and discovery must use the same registration.
state: yes | lib/src/test_lock.dart:160 | A later status must not hide an invalid retirement.
concurrency: yes | lib/src/test_lock.dart:918 | HEAD can change during manifest preparation.
boundary: yes | lib/src/workflow_loader.dart:3707 | Matching a guard by spelling can impose locks on another module.
volume: yes | lib/src/test_lock.dart:3099 | Every claim on a shared path counts, including claims outside the selected subtree.
harm: yes | tool/ci_suites.dart:153 | A skipped suite can hide a regression.

### [context] Requirements at d797516

1. Bind each format's policy only for its owner. Validate every pairing, even when the setting or guard is absent. Preserve scalar patches and all v1 selection modes.
2. Enforce direct child ownership and retirement across the whole graph, independently of status. Preserve diagnostic order and the two existing status checks.
3. Keep the waiting parent's lock priority without granting authority, repeating a lock check for display or changing ordinary completion. Keep guidance tied to the same snapshot as the action it describes.
4. Keep one comparison implementation for locks and review. Preserve live checks, offline evidence, old unassigned manifests, grants, upgrades and all callers, including tools.
5. Prove B works without C. Capture current output before edits and compare every tracked history prefix outside the tests.

### [decisions] Use the existing module

The five checks already live in modules/default/shipped_modules.dart:380-407. Keep those registrations, their non-negatable guards, prepare, approval, snapshot and replay functions. No second registry, new module ID, dependency on cycles for locks, YAML change or public API addition. Omission selects the host's v1 profile. An empty selection gets none of it. Keep A's dependency and collision checks, including reverse selection order. Never infer ownership from a command, field, kind, status, module ID or check spelling in core.

Keep test_lock.dart, comparison_scope.dart and code_review.dart at their current lib/src paths as shipped implementation. Only test_lock and code_review import comparison_scope. Removing the three incoming core imports of test_lock also cuts off comparison policy. There is no separate comparison registration to move. Keep ComparisonSource as the existing host input. Do not copy the comparison code or move the review policy model early.

### [modules] Load one policy per format

Register a ModuleScope.format fragment for testLock on shippedDefaultModule. Remove the key, parsing, pairing and copies from workflow_loader.dart and the TestLockSpec and KindSpec.testLock slots in core/workflow.dart. Use ModuleFragment.fields for a closed map. Require nonblank String directory and marker with today's validators. Optional integers maxFiles, maxFileBytes and maxTotalBytes default to 128, 2097152 and 16777216. Require positive count and file limit and total at least the file limit. Optional bool excludeLockedFromSize defaults to false. Keep the shipped change override true and the story omission. Return frozen plain data with defaults, never a Dart policy object from decode.

Put one typed reader in shipped policy over Workflow.extension for owner default, key testLock and path `kinds[id=K].formats[id=F]`. Use the resolved item's kind name and formatId, not the current create format. Absent means no policy. Read without copying, for example through a Dart extension on the decoded map inside shipped code. Keep the data through skill resolution, registry extension, setup and workflow copies. Use the same reader for snapshots, ancestor checks, async preparation, replay and code_review.dart:650, 1951 and 3175. Keep manifest policy serialization explicit. The size exclusion flag is not a stored manifest field.

Use internalWorkflowValidators like the reviewer validator. A supplied-field validator misses a guard with no setting. A transition validator misses a setting with no guard. Walk allKindSpecs and each format's effectiveTransitions. In this selected module the registry forbids shadowing its check names, so its own constants identify its guards in transition.checks. Count transitions, not edges or guard occurrences. Require exactly one manifest transition for a configured format. Require the setting for manifest, grant and upgrade, and approvalPurpose for grant. Do not require a grant, upgrade or matching local policy for ancestorTestLocked or testLocked. Do not inspect unrelated gate names. Without this module its validator never runs.

Use the existing local validation path in sync, async and setup compilation before provider discovery, and registry validation for Dart workflows. Keep the validator pure since registry validation also runs on graph builds. Return located diagnostics with rule, path, reason and repair. Use transitions[id=...] for an offending transition. For a missing transition resolve the nested format path to its YAML node in the loader's generic diagnostic location lookup at :4225. Keep the existing phrases required by test_lock_loader_test.dart. Do not add prose assertions.

### [patches] Preserve replacement semantics

Today workflow_patches.dart allows set only on an existing scalar of the same type here. A normal patchable ModuleField would insert a missing leaf, even story-v3's omitted exclusion flag. That would silently let a previously refused patch change review thresholds. Keep the original rule. Mark this fragment for the existing generic scalar replacement path with an internal ModuleFragment subtype, not an exported option or a key test. In the patcher let that subtype fall through to ordinary patch processing just as nested legacy settings do. The closed fragment validates the result. Do not change other fragments, allow missing maps, add a list rule or teach the patcher any lock names. Test replacement, absent leaves, wrong types, append and remove through Dart, disk and setup.

### [graph] Validate once before the status checks

Add two optional internal functions to RegisteredCheck, both on the manifest registration only. Nothing new on ModuleCheck or ModuleReadStep. One returns ordered diagnostics for a provisional GraphSnapshot. The other answers whether its own transition takes priority for a waiting item given that snapshot, ID and transition. These trusted internal functions read the existing graph and private replay state without mutation. No public callback sees the registry, codec or private state. No new graph copy, index of bindings or persistent cache.

At graph.dart:654 replace the direct call with dispatch over effective transition checks across all workflow formats using the graph's effective registry. Invoke each bound graph function once per registration in first binding order, even with multiple versions, sources or units. Skip unbound registrations. Append its diagnostics before the same sorted per-status walk. An installed module alone must not trigger the walk of lock claims. stateInvariant alone would miss later statuses and repeat cross-record work. Leave ancestorTestLocked and testLocked on their present snapshot and stateInvariant paths.

Adapt validateTestLockGraph in place. Keep its sorted IDs and file and proof order, direct leaf children, effective associations after upgrades, and one collectTestLockClaims with requireAssignments false across all units. Preserve invalid_task and invalid_retirement diagnostics including locations. A retired proof needs a suite under the sealed directory, the direct child and only introduced, dropped claims. Missing provenance, helpers, a live or finished claimant or a conflicting unit cannot authorize retirement. Keep separate verification and CI calls to the collector. They answer different questions.

### [interactions] Choose the waiting action, then evaluate it

At discovery.dart:1793 first require a parent kind, live status and, for a root, permission to have children now. Ask bound priority functions in effective transition and guard order, once per candidate registration on a transition. First yes wins. The shipped function says yes only for its configured, unsealed format when the status is a source or the blocked status. Read manifest presence from the already folded state. Do not run a guard to nominate a transition. Keep this priority even with zero children, live children or suggest false. Otherwise require nonempty, all-closed children and keep the current blocked completion or first suggested transition with completion fallback, including loop limits.

buildWaitingParentGuidanceDetails uses that one target. Outside its sources keep the unavailable prerequisite without running checks. Otherwise run _evaluateTransitionSnapshot once and use its refusal or warning, bound actor, person, revision and command. Keep waiting descriptions after selection. Both no-ready next and the post-close parent hint use this path. Preserve the hint's after-write graph and existing warning behavior. Descriptions only render. They never nominate, authorize or repeat a check.

Show uses buildItemPayload and computeNextGuidanceDetails. Prime uses _projectLiveItem. Each calls selectNextGuidanceChoice once per projected item, consumes the candidates and active reads and keeps its own read priority. Neither uses the waiting override. Keep first blocked command versus viable action, missing actor and conditional routes, restricted actions, session grouping and escaping. Count once per candidate, not once for the whole item. Two different transitions can legitimately ask about the same ancestor.

Ready next needs one correction for this requirement. graph_eval.dart:838 already runs activation snapshot guards, then engine.dart:1265 renders the chosen item as if no guard had run. Pass the successful activation transition through the internal item guidance calls. For that exact transition on that same item and snapshot, reuse guard success instead of invoking snapshot guards again. Still derive terminal and conditional metadata, and keep the read evaluator's edge logic. A live handler preview is not a read-only edge decision. Never skip other candidates, actual command checks or graph invariants. No lock guard is legal in a gate. For no-ready next retain previewSummary and the :2093 skip with --person. Do not rerun a refused gate for an explanation. No new provider, Git or prepare calls for display.

### [state] Live commands, replay and advice

- Open without a manifest. The creator may lock on the declared source. Child activation fails with test_lock.ancestor_unlocked and submission with test_lock.required when reached. An empty manifest needs a reason instead of red evidence. Preview, refusal and block or resume do not seal. Replay without the event stays unlocked. Eligible waiting parents prefer the manifest action. A blocked parent cannot execute it just because it appears.
- Locked, including an empty manifest. Refuse another lock with test_lock.already_locked. Replay preserves the manifest position, policy, files, digest and associations. Activation may proceed subject to the other guards. Hide lock priority, not the normal blocked or completion advice. Preserve the one-child inference and accepted legacy unassigned cases. Only a nonempty unassigned lock may gain one append-only upgrade against the original commit and parents. It changes ownership evidence, not the manifest, grants or waiting state.
- Owner grant. Check the current old digest, named replacement commit, mode, size, marker and exact diff. Keep the owner approval subject, reason, receipt, revision and configuration rechecks. Preserve the current policy inputs for preparing a grant. Replay checks the chain and uses the latest grant per path, retaining every grant for reviewer context. A grant neither unlocks nor becomes an automatic next step. Denial, stale input and malformed evidence publish nothing.
- Changed after locking. Verify the named committed tree, not working files. Reject wrong mode or digest. Allow only the recorded bytes, latest granted bytes or exact permitted pending-line deletion. Submit may retain the pending marker. Pass and finish may not. Offline replay verifies recorded proofs, positions, digests and grant references without opening Git. Guidance sees a sealed lock, not today's file contents. A suggested submission can still fail tree verification.
- Missing file. Refuse with test_lock.file_missing unless the committed suite qualifies for retirement, including the case-alias check. CI also checks discovered presence. Preserve proof agreement for pass and tested trees. Replay validates the stored retirement against all claims. Guidance never scans files or suggests relocking.
- Finished or cancelled child. Neither outcome removes the lock. A finished task is not dropped. Only the workflow's dropped outcome can support retirement. Closed children no longer hold up normal parent completion. Closed parents get no waiting action but their claims still count. CI requires assignments even on old and closed units, skips a present suite only for exclusively introduced, live unit and live task claims with verified bytes, and runs other present suites. Keep the existing distinction between missing live files and historical closed-unit files.

### [comparison] Keep proof and comparison order

Keep manifest HEAD, tree, distinct parent trees, size-before-blob checks and final HEAD check outside the store lock. Preserve lockBaseline's case and file versus directory conflicts across every parent, exact line endings, binary and diff limits and Git failure order. Grant diff and reviewer correction context use the same comparison functions. Do not add a HEAD requirement to a named historical upgrade or replacement.

In code_review keep verification before submission comparison. Only exclude verified manifest paths from size when the effective format says so. Preserve cumulative and round bases, pinned raises, exclusions, reviewed-tree digest, citations and packet data. Keep pass verification, finish verification of the pass and applicable tested commit, testLock and testedTestLock, active grants, retired entries and proofDigest. Preserve offline replayTestLockProof calls and evidence field resolution, including renamed fields. No new event key, stored default or replay adapter. Keep tool/ci_suites.dart and tool/test_target.dart on the same shipped functions.

### [changes] Answers that differ from main

- With default absent another module can now declare a format fragment named testLock. Main refuses duplicate ownership. Its author supplies its own grammar and guards. Without any owner the field is unknown. A custom guard named testLockManifest, testLockGrant or testLockUpgrade no longer triggers shipped pairing, purpose checks or waiting priority. A workflow that paired an unrelated manifest guard with the old core field must remove the field or declare it in its own module. To use real locks select the shipped default and its guards. Reclaimed external gate names keep working.
- Bad shipped settings now use module field diagnostics. Pairing errors come from local validation, so another error may come first in a multiply broken document. Fix the indicated path and then the remaining faults. A callback allowed to read default settings can now see the frozen testLock map at the format path instead of null. Do not use absence as a feature probe. Undeclared access stays forbidden.
- Dart code using the internal TestLockSpec, KindSpec.testLock constructor argument or getter must use the shipped format setting instead. No repository test or tool constructs it. Dart-built workflows using shipped lock guards without matching settings now fail registry validation rather than waiting for execution. Supply the matching format setting and binding. No supported public constructor gains a required argument.
- A successful activation snapshot guard in ready next runs once instead of twice for the same suggested transition. A stateful custom guard that changes its answer on the second call loses that second result. Return a stable answer for the snapshot and do not rely on display side effects. Preserve unrelated gate and handler behavior.

No other changes intended. No different answer for default records, older formats, old proofs or grants. No automatic reinterpretation under a different module selection. Keep the eleven custom differences accepted in PR 21. Two custom bugs belong to a separate change. Recheck approval.dart:54 and :334 and engine.dart approval paths for child approvals without a purpose, and graph.dart:50-58, discovery.dart, prime.dart and engine.dart for roots without owners. B does not decide either behavior. If main moves, refresh these overlaps, selection, patches, registry copies, guidance counts, imports, captures and replay baseline before breakdown or build. Return new differences or missing prerequisites to the owner.

### [split] Findings and imports after B

A at d797516 owns G1, role checks in 2.1, conditional dependencies in 2.2 and their 2.3 captures. B closes D1, D4, the lock parts of A1 and A11, comparison reachability, B1 waiting priority and their 2.3 captures. Keep D2's _test.dart suffix for separate suite configuration work and D3's stored task key and wording for separate vocabulary work. The patch replacement rule and successful guard reuse above are needed for compatibility and single evaluation, not general patch or edge rewrites.

After B the only permitted direct exceptions reachable from core under lib/src are core/checks, discovery, engine, graph and guarded_commit to release, and codec, engine and release to triage. Remove any already gone. No path to test_lock, comparison_scope, code_review, review, modules/default or host facades. Check resolved imports, exports, parts and conditional paths at review. The locked seam_import guard allows stale edges and treats comparison_scope as a helper. Keep it intact. Shipped callers and tools are not core exceptions.

Plan C only after B merges. C owns exact equality in 2.1, remaining 2.3 captures, the rest of A1, A2, A3, A4, A6, A8, A9, review and proposal A11 and remaining B1 to B3. That includes proposal pins during recovery, code review and packet choices, CI evidence, HEAD revalidation, ungated fallback before a gated release, and moving cycle, reviewer and verdict-role readers out of triage. The earlier gated alternative stays outside the route fix. Note 3.5 belongs to C, both extra read-only ModuleCheck and ModuleReadStep phases and patch rules for reviewers, attachments, choices and raiseRules.

Part III follows C and owns C1 to C5, release receipts, recoverable writes, generated tasks and generation A11. E1/E3 own shared formats and codec triage. F1/F3 own planId and core wording. Plans 14, 3, 5, 6 and 7 own attested confirmation, story delivery, depth, finding triage and publication. None is a prerequisite for B.

### [limits] Size and order

Estimate four tasks in two sequential story groups, one changed capability, workflow-owned test locks and their comparison proof. No spec files. First bind the format, pairing and all policy readers including review. Then move the graph invariant and waiting priority together and prove compatibility. Capture before either group. At breakdown declare dependencies on creation. Review, pass and finish each story on its reviewed code before committing the next story's code. Later code can make finish refuse the checkout.

A's six tasks cost 512 KB instead of 440 KB. Four at that rate cost 108 KB code, 7 KB docs, 81 KB tests and 145 KB records. Budget 110 KB code and tools, 8 KB docs, 145 KB tests and captures, zero generated and 190 KB records. The test allowance covers A's actual 122 KB plus cross-unit, old proof and guidance cases. Total 453 KB, about 160,000 review tokens at three bytes per token plus context.

Recount the whole branch after each group and before review. Stop at 679.5 KB or 240,000 tokens, or sooner for scope growth, new machinery or a limit. Limits are 40 tasks, eight groups, three capabilities, 1 MB and about 250,000 tokens. Return a split to the owner if needed. The first group can ship with the existing graph and waiting calls using the new reader. The second removes both calls together.

### [verification] Prove B can merge alone

Before edits capture deterministic output from merged main on self-contained fixtures. Reuse matching seam_6915c8f projections. Cover story-v3, change-v1, older unlocked formats, renamed actions and fields, multiple formats, interleaved hosts and an unrelated public module with reclaimed names. Compare nested key sequences, types, omissions, paths, codes, argv, roles, missing inputs, choices, warnings, hashes and non-prose values. Include show, ready and no-ready next with and without --person, parent hints, prime JSON and the 8192-byte session bound, approval preview, packet, submission, pass and finish. Never match new prose.

For every state above run the hinted action with matching actor and inputs on an identical fixture. Compare actual permission, destination or refusal code, separating checks deferred to preparation. Test no, live and closed children, blocked and resumed parents, root eligibility, another unmet guard, actor-dependent routes and a refused gate. Count activation guards, priority calls, target snapshots and provider calls separately from graph checks. Verify one graph callback and claim collection per validation across formats, zero if unused, and ordered failures after leaving the manifest source. Use counting fixtures, not elapsed time.

Exercise missing, duplicate and wrong-format pairings, grant without purpose, bad map, empty strings, nulls, unknown keys, wrong types, exact and exceeded limits, default omission, empty selection, default alone, duplicate ownership and patched settings through all compilers before provider work. Test stale revision, wrong actor, malformed reports, changed HEAD during manifest reads, changed configuration during approval, repeated grants, invalid upgrade, non-child claims, missing helpers, shared paths, aliases, legacy locks, pending deletion and conflicting retirements. Check unchanged bytes on refusal and run check after successful writes. Keep test_lock_loader, planning_manifest, planning_gate, planning_grant, planning_review, git_lock_binding, git_lock_upgrade, ci_suite_selection, semantics_replay, semantics_finish, seam_selection, seam_scoped_schema, seam_module_inputs, seam_guidance, seam_output, seam_import and seam_comparison coverage green. Document ownership and compatibility in the workflow reference.

Outside tests freeze merged main's tracked .dandori tree by ID and blob. Run `mise run compare-replay -- BASE BASE STORE --json` and then BASE against the candidate SHA on identical input and policy sources. Report both SHAs, store digest, record and prefix counts and differences. Require zero differences across every nonempty prefix and full graph, including ordered diagnostics, actors, positions, seals, revisions, locks, grants, upgrades, retirements, digests, pins and release history. Keep review, reviewCycle, proposalPolicy, codeReview and testLock mappings. Reject missing, duplicate or unmapped rows. Refresh if main changes. Run `mise run cli -- check` on the integrated store.

Use in-memory stores, one injected clock per test and only test fixtures or shipped executable inputs. Never read project records or prose in tests. Use event barriers, unique temporary directories, absolute paths and explicit child environments and working directories. Await exit and handle closure. No sleeps, timing assertions or retries. Only generous outer hang guards. Run the gaming check before dependency work, analysis or targeted mise tests. Full Windows, macOS and Linux suites only on CI.

## Acceptance

- An unrelated workflow can own the same setting and check names without shipped validation, priority, claims or Git calls. Bad shipped bindings fail before providers. Scalar patch behavior stays unchanged.
- The default workflow keeps every existing lock and proof. Invalid ownership and retirement still fail after status changes. Graph work counts and diagnostic order match the design.
- Captured commands and JSON agree with main across the lock states. Guidance uses the selected action without repeating lock guards for display. Stale or invalid evidence writes nothing.
- Core no longer reaches lock or comparison policy. The import budget holds, old-versus-new replay has zero differences and the integrated store passes check without migration or resealing.
- Targeted fixtures and three-platform CI pass with protected expectations intact. B can merge without any work from C or part III.

## Open questions

None.

## Notes

The owner split delivery 13-II on item 609. See p-fc48af457dd80ae8e80a065fa42f4231 for A and ec23113 for the earlier combined design. This plan covers B only.
