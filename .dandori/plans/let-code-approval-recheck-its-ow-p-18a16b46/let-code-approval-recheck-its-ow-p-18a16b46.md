---
format: 3
id: "p-18a16b46693eacdc26662604722a1a42"
kind: "plan"
status: "review"
summary: "Let code approval recheck HEAD, reject unsafe Dart review routes and verify review output, CI evidence and the exact imports left in core."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T00:01:22Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T00:01:36Z","cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"38e95e903b2a983575e4c6c86d512da9978223e5bd8ede7fb240724711fcbf0f","structure":"72b3051014aac807025e273592795c852452a0c722270fa6b75d346ce33ebd5d","Why":"21608a8f0cb41794fdb56329a2ceaf635ba5d1ef86e82dda2d1ecc904b31e968","What":"527774349f4de0f5618932a0bd17ae2ce341b1b0f668c894162c8c0dcccea41c","Risk":"22676cc619b7c242da7798874face36330e25eabda69a2e3ed17a347d37228a0","Plan":"13b4873df07e600caca75825d77fa244879dc2d8223c211a0e936923d4459b4e","Design":"d82ad89d39d2f3be3f7e769f34e167ebfd69ddb6025f6e66209c5613fcafdcd1","Acceptance":"9e40f2e43f166c85b6fccf19a7166218e1e4ec5f1274b82c475a2763af676baf","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"eda342b8311513c5dc0bab2eef61a02f0af1d2c8bbe9bdc7dc271d99943978cc"}
---
# Let code approval recheck its own checkout

## Why

An approval subject can contain a string called `candidate` without describing a Git commit. Today the engine reads HEAD anyway. A separate problem affects Dart hosts. They can put a fallback before the release route and let a review choose a destination that replay refuses. The YAML loader already rejects that order.

## What

Finish delivery 13, part II C.iii against 9961cea. Give the check that prepared an approval control of its final check. Reject the unsafe order on code requests and revisions. Prove that the selected module owns code review, packets, CI evidence and guidance. Check the exact remaining imports into deferred policy.

Keep the default workflow, commands, JSON keys and order, records, seals, digests, locks and replay. No migration or resealing. No new review features, confirmation modes, publication, forge hooks, external plugins, story delivery, generation or recovery work. Do not change shared formats, the finding matrix, registry visibility or other CLI follow-ups.

## Risk

Users: Owners approving a submission, agents acting on review packets, workflow and patch authors, Dart hosts, CI and people reopening old stores.
Threats: An agent runs commands out of order, edits a locked test or submits stale or malformed evidence. HEAD moves during confirmation. A workflow or patch orders edges badly. A trusted module author replaces a subject but keeps the wrong check.
Scale: Each validated workflow and resolvable format, one prepared subject per action and the existing Git calls. No extra graph walk, history fold, provider call or checkout read per command.
Good enough: High risk. Refuse before publishing the action. Keep the existing guarded write and local Git proof. Exclude malicious modules, deliberate forgery, a hostile local user, hand edits beyond current check coverage and several machines writing one store.

## Plan

Opus 5.6 reviews the design in at most two rounds and says what to delete. Only the owner accepts. Then Astra writes the breakdown and failing tests. Trace each promise to acceptance before locking. A fresh Opus 5.6 worker builds. Astra reviews code in at most three rounds. Later rounds check fixes and their effects. After the design cap allow only a short check of the reviewer's own exact replacement text. Take remaining blockers, new machinery, changes of scope and limits to the owner. Only the owner merges.

At design review, code review and the PR gate, block default rules, names and shapes in generic execution, patch rules, public module contracts and callback inputs. Otherwise require concrete steps showing a broken requirement, harm under the stated threats or regression from main. List other notes once.

## Design

### [triage] Where a mistake matters

components: yes | lib/src/core/checks.dart:159 | The approval preparer and the guarded writer must agree on one subject.
state: yes | lib/src/code_review.dart:285 | A live fallback can contradict the recorded round limit on replay.
concurrency: yes | lib/src/engine.dart:3726 | A commit can change while a person or provider responds.
boundary: yes | lib/src/modules/default/shipped_modules.dart:257 | A Dart host can supply an order that YAML refuses.
volume: yes | test/seam_import_test.dart:90 | A single indirect import can connect every engine client to shipped policy.
harm: yes | lib/src/comparison_scope.dart:1082 | A different checkout can invalidate the evidence for completion.

### [context] Requirements and findings on main

1. Reject an ungated fallback ahead of a release gate on the same request or revise source. Leave earlier gated alternatives alone. Preserve live choice, pins, legacy fallbacks and replay.
2. Recheck the exact submission after confirmation, without teaching core what the subject contains. Keep refusal order, receipts and the fresh graph checks.
3. Keep the shipped policy and wire output for submission through completion, including both checkout modes. Show that advice and commands use the same recorded facts. No default behavior when the owner module is absent.
4. Account for every remaining dependency on deferred policy and detect stale allowances. Merge without part III.

The audit used 93b0a02. At 9961cea the checks, read steps, descriptions and option choices already come from `modules/default/shipped_modules.dart`. The registry in core does not register them. `code_review.dart`, `comparison_scope.dart` and `test_lock.dart` are shipped implementations, not engine dependencies. Keep them there. The code review key and rule test in engine.dart:3726-3772 is still real. The fallback report predates workflow_loader.dart:3012. That check rejects any later edge from the same source step after an edge with no gates, even a loop or restore. Keep it.

A scratch export of 9961cea compared main's validator with the proposed rejection cases, not a candidate build. For each of change-v1, story-v2 and story-v3, the bundled request and revise orders compiled. Moving the last edge first failed in all six. Main's shipped registry accepted 540 small Dart definitions. The factors were request, pass, omitted role, revise or unrelated, three first gate lists, three later checks, same or separate sources, both orders and base or override at version 1 or 2. The proposed rule changes 18 results, six per version placement, half with a negated release check. The other 522 stay accepted. These were validation probes, not claims that all the graphs could complete a review.

### [limits] Size and order

Two tasks in two sequential story groups. Two changed capabilities, code review routing and approval execution. No new spec files. Include the evidence and import tests with the behavior they protect. C.ii cost 377 KB for three tasks in two stories, with 58 KB code, 109 KB tests, 16 KB docs and 194 KB records over five code rounds. No reader or model relocation here. Allow 34 KB code including tools, 145 KB tests including 36 KB above C.ii for the two checkout modes, confirmation cases and import fixtures, 10 KB docs and zero generated. Keep both stories' record cost despite one fewer task. Allow 240 KB for records, 46 KB over actual for another round and repeated acceptance and design text, below C.ii's 261 KB record allowance.

Total 429 KB, about 153,000 review tokens at three bytes each plus 10,000 context. Stop at 643.5 KB or 229,500 tokens, sooner for scope growth or any limit. Limits are 40 tasks, eight groups, three capabilities, 1 MB and 250,000 tokens. Count the whole branch after each task and before review. Return a split to the owner if a stop fires.

Capture main before edits. First cover route validation with the review cycle, packets, advice and CI proofs. Review and finish that story at its reviewed code before starting the next story's code. Then move the approval recheck with its tests and the final exact import guard and integrated comparisons. Declare dependencies at creation. Each locked suite must pass with its own task and its predecessors. The guard checks a boundary that already holds, not a reason to create a third task. No locked edit. A search of test and tool found no construction or destructuring of ApprovalPrepareResult, no prepareApprovalAsync use and no direct call of either approval preparer. Keep the custom release patch in code_review_unit_test working. It puts the fallback last in the final document. Stop for owner permission if any protected line must change.

### [decisions] Use the existing checks

Use the shipped internalWorkflowValidators list for the route rule. validateTransitionBinding alone runs during YAML binding, not on direct Dart registry validation. Use the existing prepareApprovalAsync result to carry one optional operation. A snapshot runs too early. Rerunning preparation repeats Git and evidence work. No public type, callback, constructor change or export removal. No new RegisteredCheck field, public check phase, description, setting, module ID or reservation of an event key.

Dart 3.14.3 already supplies closures, Future, Uri and set difference. The existing ComparisonSource supplies HEAD. Crypto is the only runtime package. Use the project's analyzer 14.8.0 and test dependencies as installed. The analyzer's UriBasedDirective and NamespaceDirective.configurations expose all alternatives, as the locked seam_import and seam_lock_guidance tests demonstrate. Their walkers are private and the first tolerates stale entries. Use a companion test, not a parser or a change to either lock. Checked pub.dev/packages/dependency_validator, which checks package declarations, and pub.dev/packages/directed_graph, which supplies graph operations. Neither defines allowed file pairs or knows which ordered transitions replay checks. No new dependency, fork, licence obligation or service. The new decisions are Dandori policy over existing inputs.

### [modules] Validate the effective route

Add a final validator to the shipped default list after validateRaiseRules. Keep the predicate with the code replay rules. Look at each kind's effectiveTransitions, not only its command map. For each kind validate the effective version entries in declaration order and the base where it resolves. Use resolveKind on the kind's version keys and its base format number for YAML or global formatVersion for Dart. Visit a repeated version once. Do not trust fromYaml to skip validation or validate an unreachable shadowed base instead of the override. Do not change allKindSpecs or other validators.

Match transition.checks as replay does. Include codeReviewRevise regardless of role and codeReviewVerdict unless the effective role is pass. The shipped registration owns these names. An unrelated module using them without the shipped module gets no rule. Resolve gate IDs through Workflow.gates and reuse _edgeHasCodeReviewReleaseGate. It sees a codeReviewRelease reference anywhere in the gate, including negation and compound gates, as replay does. No test on command, gate ID, current release spelling or current limit. A past pin can name another destination.

Within one transition scan edges in order by fromStatus, the key used by edgesFromStatus. Remember the first ungated edge per source. Reject a later release-gated edge from that source to a different destination. For fixed edges compare target status, the value history records. Treat restore as a distinct dynamic destination from a fixed one. Do not infer the restored status. For repeated Dart edges keep enough to notice two distinct ungated destinations before a gate. Stop at the first violating later edge and name the first conflicting earlier edge. No gate execution. Leave absent references to existing binding checks. Do not reject an earlier gated edge, a different source or transition, an unrelated later gate, a pass alone or two edges to the same destination. No changes to the first-passing selector or replay.

YAML already checks step identity, unique destinations and fallback order on the composed document before binding, skill resolution and providers. Omitted gates and an empty list mean unconditional. Keep existing type and reference errors, including explicit null or a non-list where a list is required. No layer-by-layer order check. On direct Dart input use the typed edges and checks, with empty lists by default. Null or a wrong type for a non-nullable list or member is a Dart type error, not a new decoder. Omitted verdictRole stays optional. YAML rejects null, wrong types and unknown roles. For Dart prefer a valid scoped pass or request for that transition ID, then the typed host fallback for missing, null, wrong or unrecognized values or no ID. With neither, code verdict means request.

### [approval] Recheck the prepared subject

Add `Future<Diagnostic?> Function()? recheck` to the internal ApprovalPrepareResult record in core/checks.dart. This is a required record field with a nullable value. Mark it internal. Set it to null in all failures and both results of prepareTestLockGrantAsync. On success prepareCodeReviewAcceptanceAsync closes over just the checked submission candidate string, item ID and non-null comparison source. Return an operation taking no arguments. No graph, mutable subject lookup, provider reply or new callback context. Never put it in a payload, preview, prompt, receipt, replay state or stored field. It belongs to one preparation, not the registry. Only internal preparers supply it and the guarded writer invokes it. Existing Dart access through an inferred registry result remains possible. No public ModuleCheck or ModuleReadStep access.

Keep the first verification through verifyExactCheckout, including on dry run. Missing comparison gives code_review.no_comparison before submission lookup. Keep no_submission, invalid_submission and initial HEAD errors on report. One exact HEAD read on reaching verification. Use the same candidate for the prepared report, subject and final read. In engine.dart:3358 replace the pending operation whenever a non-null subject replaces the current one, even if the operation is null. A null subject contributes neither. Leave event collisions, prompt accumulation and failure order alone. Ordinary buildApprovalSubject starts without an operation.

At the current non-preview site after the external reply passes exact owner, channel, reference and subject validation or the terminal answer passes the action-prefix check, await the pending operation once outside the lock. Preserve this point even on a custom path with no prompt. A terminal suffix still resolves on the fresh graph afterwards. EOF, bad prefix, denial, invalid reply, provider failure, failed preparation, dry run and offline replay do not run it. A correct prefix with a wrong ID still reaches it. No retry. It is not a guarantee against a later HEAD move.

Use the existing exact comparison in shipped code, keeping the second read's diagnostic details distinct. A different HEAD, even a descendant with the same tree, returns code_review.head_mismatch. A FormatException reading HEAD returns code_review.git_error. Keep location ID, field candidate, reason and repair on this second read. Do not broaden exception handling. Return the diagnostic with exit 1 before proceeding. No event, receipt, index change or other write for the refused action. Keep unrelated pending repair behavior. On success leave source reread, fresh graph, typed reference, actor, revision, receipt, lock proof and publication checks at their existing sites. Do not move Git work under the lock.

### [state] Replay the facts already recorded

The first submission pins policy, including step, release, limit, reviewers, ranks, instructions and raises. Keep cyclePolicy separate. Keep current input admissibility checks and pinned selection, floor, carry-over, exclusions and citation checks. Preserve the effective policy fallback to legacyRounds and the current release for unpinned records, including the first release-bearing step ambiguity. Never write a missing pin during replay. Keep _shouldEnterCodeRelease, the batch count starting at one, total rounds, request blockers, pass clearing on revise, handoff to a different implementer and authorization without a swap. Preserve code_review.release_route on inconsistent recorded destinations. Recheck the accepted report against the same submission position, candidate, tree, submission digest, rank, level, proposal pass, locks and generated IDs as on main. No HEAD lookup offline.

Keep prepareCodeReviewFinishAsync and replayCodeReviewFinish in code_review.dart and finishEvidence in comparison_scope.dart. Use the latest pass position and candidate, not the current HEAD or a hint. Preserve strict live keys and order of refusal. Require checkout, pass, candidate, HTTPS url, nonblank runId, positive integer attempt, full tested SHA and success conclusion. Only pr-merge takes positive integer pr and full head SHA. Keep the report key and ci result, including order and optional fields. No network lookup.

HEAD must descend from the candidate with the same reviewed tree and remain stable across verification. Direct requires the same ancestry and tree independently for tested. For pr-merge the PR head must descend with that tree. Tested must differ from head and candidate, have that head as second parent and match the tree. Keep checkedHead, ancestry flags, merge parents, passTreeDigest and testedTreeDigest from the proof. Keep testLock and distinct testedTestLock proof rules and retirement agreement. Replay validates the stored report against the latest pass, its tree digest when present, the recorded ancestry, parents and lock evidence. No new live Git reconstruction, key restrictions or stricter legacy parsing offline.

### [interactions] Keep guidance and execution together

Keep discovery, prime and the shipped descriptions. On an open item show and ready next use buildItemPayload and computeNextGuidanceDetails. Each selectNextGuidanceChoice selects active reads once and evaluates each suggested candidate once. Ready next also checks activation for readiness. Keep the separate no-ready path and person filter. Prime uses that choice, prefers the first active read and selects options again in the shipped prime description. That is two selections, not two guard passes. Count optionChoices once per applicable binding per selection, even if the option is not declared. No projected choices without the declared option.

Waiting next and the post-close parent hint use buildWaitingParentGuidanceDetails, the latter on the new graph. Keep parent eligibility and lock priority. A displayed shipped row selects its target twice including the description. The description selects active reads once. The builder evaluates the chosen snapshot once in a source status and zero outside it. Count priority calls, description calls and actual checks separately, including PR 27's ordering work for impossible custom actions. Do not multiply a per-row count into a promise for the entire command.

The packet registration supplies reviewer IDs from latestSubmission in order, null without a submission. Keep the difference between absent and empty options, primary and alternate reads, actor roles and placeholders. Summary and role packets retain their distinct keys. Keep riskBar, scenario and acceptance from declared sections, pinned instructions and legacy skill lookup, drift notice, exclusions, diff reconstruction and Git calls for the role packet. Do not add a submit field. Keep waiting review and reviewers when applicable, openBlockers, total round and pinned roundLimit when present. Only completion with a pass candidate gives ci, with runBeforeNextStory and dispatchAtPassHead true and conclusion null. This does not claim CI ran. Display adds no preparation, provider, Git or replay pass.

On identical fixtures run the indicated command with the suggested actor, revision and complete inputs. Compare target, permission or diagnostic code at the snapshot boundary, then test preparation and finish separately. Cover show, ready and waiting next with and without a person, prime and session, and the actual close result. Preserve conditional advice for multiple routes and known limits for a negated actor check without an actor or a first unusable step. Do not fix them here.

### [changes] Answers that differ from main

- Direct Dart definitions with the conflicting order in Design#modules now fail registry validation, including a version override at the global version. Move the fallback last. This also applies when reopening old records under that invalid configuration. Correct the workflow, not the records. The only new code is `code_review.release_order`. Return a Diagnostic at `transitions[id=T]` or `kinds[id=K]` without a transition ID, field edges, with action, source, both edge IDs and repair. Keep the registry FormatException and engine workflow.invalid exit 1. Existing structural and shipped validators run first. Within the new rule use kind order, version keys in map order then the base version if not seen, effective transition order and edge order. No new YAML line or first error. Keep the existing failure at the later edge for YAML and final patched YAML.
- An internal or custom approval subject containing a string candidate without a recheck no longer triggers Git, including when that key would have caused a refusal ahead of fresh validation. No shipped non-code subject needs this. An internal preparer depending on the accidental behavior must supply its own operation. There is no YAML switch. Missing or null candidate and other types on unrelated subjects still do nothing. Code acceptance still refuses missing, null or wrongly typed submission candidates. Each format uses its own bound transition and submission.
- Dart users constructing the internal result or assigning it to the old exact record type must add recheck, normally null, or infer the returned type. Omitting the field or using a wrong callback type fails Dart type checking. Existing field reads work. No change to public constructor parameters or exports. A host copying the shipped registration must retain its validators to get the new check.

No other change intended for workflows, patches, modules, hosts or old histories. Retain the accepted behavior of PRs 21 and 26 through 29. Report further differences before extending scope.

### [imports] Exact exceptions after C.iii

Use these eight direct pairs under lib/src with .dart implied. Only core/checks, discovery, engine, graph and guarded_commit may import release. Only codec, engine and release may import triage. Require all eight, not a subset. Neither target is an ordinary helper. Continue through both.

Start at engine, workflow_loader, codec, graph, integrity, discovery, prime, core/checks, core/workflow, core/configuration_types and core/modules. Include workflow_patches as a root so the host's patch entry cannot hide a dependency. Other neutral helpers are approval, graph_eval, guarded_commit, json_strict, skills, store, store_index, store_layout, types and yaml_subset. Use exact implementation paths, not basenames or directory grants. Resolve relative and package:dandori URIs from each library, including exports, parts and every conditional choice. Ignore SDK and other packages. Fail on parse or unresolved local paths. Visit each file once but collect each direct pair before skipping a visited destination. Reject any other local path, including comparison_scope, code_review, test_lock, review, modules/default, host wrappers, CLI and bundles. Compare both set differences and show the offending paths.

Prove this with a small in-memory graph through the same walker. Include cycles, two callers sharing a target, a stale allowance, a new caller to a deferred file, a transitive forbidden package link, a conditional export and a part. Run it on the actual libraries too. Keep locked seam_import, seam_module_views and the B and C.i boundary checks. By hand check unused types, new roots, re-exports, symbols used inside permitted files, default decisions hidden behind neutral names, callback inputs, commands embedded in prose and docs. A path check cannot establish those facts.

### [split] Who owns the findings

Part I closed A5 and B5. Leave the residual shared finding validation and matrix in triage to finding triage work, plan 6. A closed G1, role guard 2.1, conditional dependencies 2.2 and their 2.3 captures. B closed D1, D4, lock A1 and A11, comparison reachability, waiting lock priority in B1 and their captures. PR 27 fixed child approval ownership and ownerless roots. C.i closed proposal A1, A6, proposal A11 and B3 with captures. C.ii closed A8, A9, review A11, settings A2, the triage reader move, patch rules in 3.5 and their captures. Extra public phases in 3.5 have no use here.

C.iii closes A10 and the Dart route gap. Close remaining A1 and A2, A3, A4, B1 and B2 by proving existing ownership and behavior, not by moving registrations or files again. Finish 2.1 and 2.3. Keep E2's closed criteria and riskBar roles at workflow_loader.dart:2202 with separate section vocabulary work, not the packet change. E1/E3 own shared formats and codec triage, D2/D3 suite configuration and wording, F1/F3 planId and other core wording. Plans 14, 3, 5 and 7 own confirmation, delivery, reviewer catalog and publication. Plan 6 owns depth and finding triage.

Part III, PR 22, owns C1 through C5, generation A11, release receipts and recoverable writes. Recheck its plan on merged C.iii before acceptance. Recount actual imports, remove displaced release and generation edges from the exact list with their last users and preserve the codec exception until its owner moves it. Recheck releasedChildIdsOf in approval and waiting, pinned proposal source projection during repair, generated IDs and ordering, pending repair versus guarded publication, approvals and replay captures, locked callers and size. Do not require part III for this PR.

Keep the existing allKindSpecs omission for other validators, matchEdgeForHistoryEvent's restore before later fixed edges and the damaged pinned changedLines threshold crash at comparison_scope.dart:486. Leave restore last. Earlier gated alternatives can still win at the limit. Replay also searches across the transition for release edges rather than filtering all tests by source. Do not change either behavior or claim every custom graph replays. Report those limits separately.

### [verification] Prove independent delivery

Capture deterministic 9961cea outputs before edits. Reuse seam_output, seam_lock_guidance, seam_proposal_policy and seam_review_history. The last already covers open, lock, ready, parent hint, submission, both packets, changed settings, request, resubmit, pass and direct finish. Add missing projections for revision, batch limit, handoff, reassign, authorization, raised code approval preview and receipt, both CI modes and refusals. Compare nested key sequences, types, omissions, non-prose values, ordered choices, reason codes, positions, hashes, argv and diagnostic fields. Keep terminal escaping and the 8192-byte session bound. Never assert explanatory wording.

Repeat the generated matrix on the candidate. Exercise sync, async, setup, disk and direct Dart registry paths, an override at the global version, renamed actions, guards, gate IDs and supported evidence fields, omitted and empty module selection, both module orders, unrelated reused names and interleaved hosts. Check the fallback first and last, different sources, multiple release destinations, compound and negated gates and the earlier gated limit. Exercise story-v2 and v3 and change-v1 below and at the limit with pinned and legacy records. Change current release and roster after submission. Compare live and offline destinations and state after each supported write. Keep existing restore and fallback cases unchanged.

Drive terminal and provider tests with an acknowledgement at confirmation. Change HEAD, fail the second read or leave it alone. Check counts and order for all exits in Design#approval, including stale revision, wrong actor, configuration drift, a purpose-bound unrelated subject with candidate and replacement of a prepared subject. Compare stored bytes and writes on refusal. Test an edited locked path, malformed or stale reports, wrong citations, missing, failed and stale CI, wrong trees, wrong second parent, moved HEAD during finish and a store-only descendant. Reopen, run check and corrupt individual proof facts in self-contained replay fixtures. Assert the existing rule and path, not text. Keep approval_channels, approval_providers, approval_owner, seam_guard, semantics_finish, semantics_fold, semantics_citations, code_review_unit, cycle_handoff, review_replay_extra, seam_review_hosts and the existing boundary and guidance suites green. Document the host rule, recheck and known limits in docs/workflow-reference.md.

Outside tests freeze merged main's tracked store by ID and blob. Run `mise run compare-replay -- BASE BASE STORE --json` then BASE against the candidate SHA on identical bytes and policy sources. Require zero differences across every nonempty prefix and full graph. Compare review, reviewCycle, proposalPolicy, codeReview and testLock, ordered diagnostics, actors, blockers, pins, positions, grants, seals, revisions, digests and release history. Reject missing, duplicate and unmapped rows. Report both SHAs, inventory digest, record and prefix counts and differences. Refresh evidence on a changed base. Run `mise run cli -- check` on the integrated store.

Use memory stores, one injected clock per test and only test fixtures and shipped executable inputs. Never read project records or prose in tests. Isolate real processes with unique temporary paths and explicit working directories and environments. Await readiness, exit and handle closure. No sleeps, timing assertions or retries. Use generous outer hang guards only. Check gaming before dependency work, analysis, tests and comparisons. Format before locking. Run targeted mise tests locally and the full suite only on Windows, macOS and Linux CI.

## Acceptance

- The selected shipped module refuses the conflicting Dart routes in Design#modules. YAML keeps its earlier check. All other generated results match main. No change to live selection or replay.
- Only the operation supplied with the current subject runs after confirmation. A stale or unreadable checkout refuses the action without publishing. Unrelated candidate keys cause no Git read.
- The default packets, guidance, rounds, approvals and CI evidence agree with main and the exercised commands. No stale evidence, malformed report or edited lock gains permission.
- The eight exceptions match exactly. Both a new forbidden path and an unused allowance fail. No protected test changes. Replay has zero differences, the integrated store passes check and three-platform CI passes.

## Open questions

None.

## Notes

The owner decides the differences in Design#changes when accepting this plan.
