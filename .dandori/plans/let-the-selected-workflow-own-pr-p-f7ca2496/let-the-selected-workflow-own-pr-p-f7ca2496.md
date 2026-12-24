---
format: 3
id: "p-f7ca24966485a4e2ff8e4191f41e290e"
kind: "plan"
status: "review"
summary: "Move proposal acceptance into the selected workflow and preserve pinned risk and source diagnostics across replay and interrupted release."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T03:26:10Z"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T03:26:54Z","section":"Design"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T03:27:02Z","cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"1ec2b33cef3a24d612ea1317d0cd62e0cbb911e8e7524e74726604d40b53e537","structure":"5b56b76874affb0afb95cd16486b5b4b2928d69440e92a69ec7feaab3f52ec17","Why":"1f15ff453c86e56f4ae77eb3373104cbbe63ae3305c8fbd872dbb07bf998a78b","What":"637ab8224e70476a59bc827ff27a4a92445e392d9a89a319a2a1afdc75425fa9","Risk":"3389d9f8228b53d7edf65b01936a974f16ed856272fb2c277c1f8f149b48252e","Plan":"0221b1b94dc2018494f392ab03e7df09ff1132352b5a90864edd8d8cf3f4dad4","Design":"e62e41c87261e03d0be40893ad4a8b4f0ee7c2d84d6c3c80487a332b176f7430","Acceptance":"d707f287e30289e41bd6b6caa166a6e854e89aefb34480d7972025b47c669f78","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"2299f03b0cb0d119bac9d451352db18687a625c07b097854ab7fdad82e902008"}
---
# Let the selected workflow own proposal acceptance

## Why

A workflow that never reviews proposals still inherits an acceptance threshold in its format grammar. The engine can read the shipped proposal's private replay state during recovery. That couples even an unrelated workflow to the rules for accepting a quick change.

## What

Delivery 13, part II C, first PR of three. Move the threshold, retained risk, acceptance gate, prompt and source lookup into the shipped default module. Keep one answer for submission, review, approval, advice, raised code risk and recovery. Let another module use the same names without those rules.

Keep the default commands, agent JSON, history, seals, digests, test locks and replay. No migration, resealing or change to protected tests. Do not change generated children, recoverable writes, reviewer selection, route order, HEAD checks or CI in this PR. No new review features, confirmation mode, story delivery, publication, external plugins or hooks for later work.

## Risk

Users: Owners accepting changes, agents following advice, projects reopening old stores, workflow authors and Dart hosts.
Threats: An agent runs commands out of order, edits a locked test or supplies stale or malformed reports or CI evidence. A workflow author sets a bad threshold. A trusted module author reuses a key or misdeclares a type.
Scale: Every format and submitted history prefix. Read one root's folded state only when explaining a reconstruction failure. No new Git or provider calls, history scans or per-item graph walks.
Good enough: High risk. Never lower a retained floor, release past an unmet approval or repair the wrong bytes. Exclude malicious modules, deliberate forgery, hostile local users, hand edits beyond current check coverage and several machines writing one store.

## Plan

The owner chooses the split and accepts each plan. Opus 5.6 reviews this design in at most two rounds. After acceptance Astra prepares the breakdown and failing tests. Compare each design promise with task acceptance before locking. A fresh Opus 5.6 worker builds. Astra reviews code in at most three rounds. Later rounds check fixes and their effects. Escalate remaining blockers, new machinery, changes of scope and limits to the owner. Only the owner merges. Check the golden rule at plan review, code review and the PR gate. No default name, shape or decision in core, public module contracts or callback inputs.

## Design

### [triage] Where a mistake matters

components: yes | lib/src/modules/default/shipped_modules.dart:328 | Submission, gates and prompts share one registration set.
state: yes | lib/src/triage.dart:466 | A smaller resubmission must retain the highest earlier risk.
concurrency: yes | lib/src/guarded_commit.dart:630 | A writer can stop after publishing the root but before the last child.
boundary: yes | lib/src/workflow_loader.dart:2484 | An unrelated module can own the same setting.
volume: yes | tool/compare_workflow_replay.dart:529 | Every prefix needs the same state projection on both revisions.
harm: yes | lib/src/code_review.dart:1255 | Losing a pin can skip the owner's decision on raised risk.

### [context] Requirements and split at 1d41d72

1. Bind the proposal threshold only to the selected owner. Keep its meaning for every format, patch layer and Dart host. Validate supplied values before provider work.
2. Preserve the first pin, highest rank and explicit acceptance across edits, restart and code submission. Preserve packet and guidance output. Explain failed recovery without teaching the engine the proposal state key.
3. Across the rest of C, bind review settings and patch rights to their owners. Keep code review, packet choices, locks and CI proof in shipped code. Reject the unsafe ungated fallback and restrict the post-approval HEAD check to its owner. Prove exact import and output compatibility.
4. Each PR must work on its own. Run old and new replay before moving on. Plan each later PR only against the merged predecessor.

A cost 512 KB for six tasks and B cost 344 KB for four, measured in Git patch bytes. At 85.6 KB per task the original eight cost about 685 KB and 240,000 review tokens. Half again exceeds both 1 MB and 250,000 tokens. Split at decisions with independent callers. The first PR leaves code review using the same proposal answers. The second can load and run every review without changing the engine's approval path. The last can then check the final import set. Allow ten tasks across the three PRs for separate captures, review and records.

### [decisions] Keep the existing registrations

The audit used 93b0a02. At 1d41d72 the proposal checks are already on shippedDefaultModule. prepareProposalPolicy, replayProposalPolicy and replayProposalAcceptancePolicy are already in modules/default/plan_review_verdict.dart. Keep those functions there. Move the state, key and accessors from triage.dart:464-489 and both checkBelowAcceptanceMinimum and augmentAcceptWithProposalPolicy from release.dart:15-67 to modules/default/proposal_policy.dart. Put the threshold declaration and reader there too. No core re-export. Remove imports made obsolete by the move.

Keep the existing prepare, replay, snapshot and augmentPrompt bindings, their guard order and negation rules. Update plan_review_verdict, plan_review_packet, shipped_modules and code_review in place. Keep needsCodeAcceptance and the code acceptance subject in code_review, including the released child IDs. Keep evaluateItemTriage, levels, triggers, design profiles and rating scales shared with the codec and generation. No second rank table or copy of the comparison rules.

Use the existing host profile on omission, no modules on an empty selection and no implicit dependency on cycles for proposal policy. Keep A's dependency and collision checks and B's lock checks. No change to default.yaml, schema bytes, generated bundle, registry selection, public API or event keys. No new RegisteredCheck callback. Public ModuleCheck and ModuleReadStep do not need more phases for a shipped registration that already has them.

### [modules] Load the threshold by format

Remove acceptanceMinimum from core/workflow.dart KindSpec, the format keys, intermediate model, parsing and both format copies in workflow_loader.dart. Declare an optional ModuleScope.format fragment on default with scalar ModuleField(type: String, patchable: true). Decode the original nonblank string without trimming its value. Reject null, nonstrings and blank strings. Read Workflow.extension for owner default, key acceptanceMinimum and path `kinds[id=K].formats[id=F]` using the resolved kind's name and formatId, never the current creation version. Return null for absence. Keep the setting through skill resolution, setup and registry copies.

Use internalWorkflowValidators like lock_config.dart to check each supplied ID against Workflow.levelById over allKindSpecs, even if no submit action uses it. ModuleWorkflowView has no level lookup. Do not add one. Give a blank, wrong Dart value or unknown level a located proposal.invalid_minimum diagnostic with the format path, field, reason and repair. Keep modules.type for YAML shape errors. Check sync, async and setup compilation before provider work and Dart registry validation. An omitted setting is still legal at load. Keep proposal.acceptance_minimum_missing on submission when needed. Do not add pairing requirements.

Use the ordinary scalar patch path unchanged. Validate type on each operation and the final string and level on the effective workflow. Do not synthesize missing kinds or formats. Keep patch order and source byte hashes. Document the setting, changes below and Dart construction in the workflow reference.

### [state] One folded policy per record

- Before submission there is no pin. Show current triage. No policy means proposal.policy_missing at the below-minimum check, not permission to release. Keep missing triage and missing structured field errors at preparation.
- On submit take the effective rank from triage and rated work. Keep trigger and work sources in order. Only a strictly higher previous rank wins and adds the floor source. Store level, rank, sources and acceptance under the first required structured JSON field, including a renamed field. Keep risk and acceptancePolicy in the result. The first acceptance map records the level ID, rank and ordered name and sha256 pairs. Keep cyclePolicy independent.
- Withdraw, request, revise and edit do not clear the floor. Reuse the exact pin on resubmit. Refuse a higher configured minimum rank with proposal.policy_drift because it would allow more work through without acceptance. A lower setting does not replace the pin either. Keep replayProposalPolicy's level and rank checks, list checks, nondecreasing floor and JSON equality of the acceptance map. Reject violations with proposal.policy_replay. Do not tighten old source entry validation or compare old pins with today's sources during replay.
- A valid pass below the pinned minimum takes the first edge to open. At equality or above, proposal.acceptance_required fails that gate and the fallback reaches passed. Only a successful owner accept opens it there. Keep review advice, risk, minimum and source order in the prompt, acceptancePolicy in the result and the exact existing approval subject and receipt. Preserve revision, actor, lock and configuration checks. Preview, denial and stale input never add an acceptance. Replay sets ownerAccepted at the bound acceptance guard, not on direct release.
- integrity.dart:802 also records whether any transition explicitly granted children. Rename the internal ReplayResult.hasProposalAcceptance field, constructor input and local to hasExplicitChildGrant. Keep its exact grantsChildren predicate. The broader hasGrantedChildren also includes merely entering a child-bearing status. Substituting it would treat direct release as approval. Only the shipped gate interprets this fact as acceptance. Keep the separate ownerAccepted and codeAccepted flags. Do not add the live explicit-grant shortcut to offline replayCodeReviewSubmit, which checks the two folded flags on main.
- Keep the proposal floor in code submission. A direct release raised to the pinned minimum without prior acceptance must wait for code acceptance where that gate is bound. The live gate reads prepared report rank when present. A display without that report cannot predict the raise. Offline replay rejects a bypass with code_review.acceptance_required. An accepted proposal does not need a second decision for that raise. Retain the proposal fields and digest inputs in code acceptance. A story without a proposal still follows its own routes.

### [recovery] Explain failures using the original sources

Release reconstruction needs the ordered source identities from the fold, not the current configuration or the release event. No existing public view exposes them. Do not parse history again, inspect a module's keys or put a second copy in ReplayResult. Add one internal, non-exported interface in integrity.dart for a replay value that can supply pinned workflow sources. Its only member is a read-only getter returning the same list type as Workflow.policySources. ProposalPolicyReplayState implements it. This is an internal projection for recovery, not a phase on public checks. No callback receives the state. Only the shipped state implements it in this change.

At release.dart:431 look only in the affected replay's state values for that interface. No value means no drift hint. Use the single projection, never combine unrelated sources. Only an executed replay check can have installed the state. Build the immutable list lazily on this error path, preserving order and duplicates and skipping entries without string name and sha256 as today. Do not change the pinned map. Keep the existing ordered comparison and added, changed, missing and reordered layer details. Empty pins or empty loaded sources give no hint.

Keep all six call sites in reconstructPendingRelease. Missing generation settings, missing triage, a count mismatch, derivation or encoding failure and a digest mismatch keep their primary error first. Append release.source_drift only there and only for differing sources. Keep the root, field, actor and time. No drift on receipt errors, complete records or successful reconstruction. A changed recipe alone never invalidates a reproducible child.

For interrupted direct pass and owner accept, retain root-first publication. Reads report pending work without writes. The next eligible live write reconstructs from loaded rules using sealed IDs, actor and timestamp. Verify every digest before publishing missing children. Preserve existing children, edited-root isolation, unrelated-root warnings and repair ordering. Never replay a confirmation. Leave guarded_commit, release receipts and generation mechanics to part III.

### [interactions] Check advice against the command

Keep buildItemPayload and computeNextGuidanceDetails for show and ready next. Each projection calls selectNextGuidanceChoice once, evaluating each suggested candidate once. Keep the first viable or blocked result and read hint. The shipped item description adds tier, risk with the retained floor, and triage after skill. Do not insert them into prime. Ready next still evaluates a suggested activation separately for readiness. Keep the no-ready preview and person-filter skip. Do not repeat a refusal for an explanation.

Prime's _projectLiveItem uses the same choice once but prefers the first active read. Its shipped description calls selectActiveReadOptions again for reviewer choices. Expect two selections for that live row, not two guard passes. Waiting next and the post-close parent hint use buildWaitingParentGuidanceDetails. Keep B's lock priority. The displayed waiting description selects the target a second time and reads active options. Only the first target selection leads to snapshot evaluation, once in a source status, none outside it. Use the post-write graph for the parent hint. Keep warnings and missing inputs. No Git, provider, preparation or new replay for display.

Use identical fixture snapshots to run each hinted command with the named actor, revision and complete inputs. Compare permission, destination or refusal code, distinguishing checks deferred until submission or finish. Count selections and checks separately. Keep the existing conditional routes and known custom guidance limits. Read the proposal packet at the active submit position. Keep round-one lines versus later diff, findings, risk, rank, levelSources and acceptancePolicy with their current omissions. A code packet takes choices from the latest submission, not the current reviewer table.

### [changes] Answers that differ from main in this PR

- Without default, a formerly accepted acceptanceMinimum now fails as an unknown field unless another selected module declares it. Remove an unused setting, select default for its policy or declare the local grammar. Another module can now claim the name without a duplicate core key. No implicit interpretation of old records under a changed selection.
- A callback entitled to read default settings can now see the threshold at that format path instead of null. Do not use absence to detect the module. Undeclared access stays forbidden.
- Supplied bad values get module diagnostics and may change which fault appears first. Correct the indicated field and remaining errors. A Dart workflow supplying an invalid extension now fails registry validation. Use a declared level and matching kind name and formatId.
- A set patch can insert a missing threshold on an existing format or correct a wrong scalar type, including null. Main requires an existing scalar of the same type. This can make a formerly failing submission work or change which new proposals need approval. Omit the patch to keep absence. Old pins still govern. Non-scalar replacements remain invalid.
- A wrong-typed set can now fail before a later patch removes the format or repairs the value. Remove the bad operation. Wrong types and append or remove use module errors where the fragment applies. Use set with a string. Missing ancestors still fail traversal.
- Dart hosts using the internal KindSpec.acceptanceMinimum argument or getter must supply or read the default extension instead. Internal triage and release imports for moved proposal symbols must target modules/default/proposal_policy.dart. Internal replay consumers must use hasExplicitChildGrant. No exported constructor gains a required argument. The comparison tool keeps its old output key.

No other changes intended. Keep A and B's accepted differences. No new answer for default or old records, unpinned reviews, old locks, grants or receipts. Report a newly discovered difference before expanding scope.

### [split] Findings and imports after C

A owns G1, role checks in 2.1, conditional dependencies in 2.2 and their 2.3 captures. B owns D1, D4, lock A1 and A11, comparison reachability, waiting lock priority in B1 and their captures. This PR, C.i, closes proposal A1, A6, proposal A11 including the explicit grant fact, B3 and their 2.3 captures. B3 already has a shipped description. No second output path.

C.ii owns review settings and their consumers, about four tasks. A8's always attachment, cycle requirement and release presence already live in review_config.dart. Move the remaining same-format release check, selection, choices and raiseRules grammar and model out of core. Keep the shipped attachment conditions and comparison predicates. Cover review A11, A9 and the settings side of A2. Move the cycle, reviewer and verdict-role readers at triage.dart:678-789 to cycles.dart and review_config.dart without core re-exports. Preserve the host construction used by review_renamed_field and seam_review_fixes, including the Dart verdict fallback. Keep a standalone cycle distinct from a review policy.

C.ii also owns the patch half of 3.5. Remove reviewers, attachments, choices and raiseRules from the engine's append list. Preserve ID-based append including omitted lists, removal and nested scalar replacement through owner declarations. ModuleField suffices for scalar settings, not for those lists. Check legacy workflowFields fall-through and the locked patch cases before choosing any new declaration. Never special-case a default path. No part of C needs extra public read-only phases on ModuleCheck or ModuleReadStep. The existing internal registrations already prepare, fold, read choices and describe. Leave public parity to a separate module API proposal if a host use case arises.

C.iii owns remaining A1, A2, A3, A4, A10, B1 and B2, final 2.1 and remaining 2.3, about three tasks. code_review.dart and comparison_scope.dart already run as shipped policy. Keep submission, packet keys including riskBar, scenario and acceptance, verdicts, finish evidence, waiting and prime descriptions and optionChoices in place. Prove them rather than moving files. Replace engine.dart:3723's candidate-key test with a recheck supplied by code approval after terminal or external confirmation. Keep it internal, not in history, preview or offline replay. An unrelated subject named candidate must no longer invoke Git. Reject an earlier ungated fallback to a different destination before a release-gated edge on the same request or revise transition and source. Inspect resolved gates and all possible pinned releases. Keep first-passing selection and the known earlier gated alternative outside that fix.

For C.iii captures cover no submission, submitted, requested changes, pass and revision, the batch limit, handoff to a different implementer and authorization. Compare live, offline and guidance at each state. Keep blocker carry-over, total versus batch rounds, first pins and legacyRounds. Test moved HEAD during approval, unreadable HEAD, stale reports, changed locks and missing, failed, stale or wrong-tree CI. A move after pass is not alone fatal. Finish requires a descendant with the same reviewed tree. Prove direct and PR merge ancestry, second parent, pass and tested proofs and offline rejection of malformed evidence. Advice shows the pass candidate for completion, not a live CI result. Never contact a forge.

The direct exception set under lib/src stays the same through C. core/checks, discovery, engine, graph and guarded_commit import release. codec, engine and release import triage. No path from core to code_review, test_lock, comparison_scope, review, modules/default or host facades. C.iii adds a companion to locked seam_import using resolved implementation roots, imports, exports, parts, conditional and package paths. Require exact equality. Prove a new forbidden path and a stale allowance both fail. Keep A's public type checks. This cannot police symbols inside an allowed file or hide registry fields from Dart hosts. Hiding them needs a separate owner decision.

One gap outside the split is A5. The shared finding validation and blocking matrix still live at triage.dart:491-676. No core caller uses them. Flag their physical separation for the A5 finding-policy owner, not a change to the matrix here. Part III, PR 22, follows all of C and owns C1 to C5, generation A11, receipts, pending writes and the release imports. Recheck the source projection there. E1/E3 own shared formats and codec triage. D2 and D3 stay with suite configuration and vocabulary. F1/F3 own planId and wording. Plans 14, 3, 5, 6 and 7 own confirmation, delivery, depth, finding triage and publication. Leave other CLI follow-ups out.

### [limits] Size and order

C.i has three tasks in two sequential story groups, one changed capability, proposal acceptance. No spec files. Three tasks at A and B's combined rates cost 60 KB code, 5 KB docs, 75 KB tests and 117 KB records. Budget 75 KB code and tools, 7 KB docs, 105 KB tests and captures, zero generated and 160 KB records. Total 347 KB, about 123,000 review tokens at three bytes per token plus context. Stop at 520 KB or 184,000 tokens or earlier for growth outside scope. Limits are 40 tasks, eight groups, three capabilities, 1 MB and 250,000 tokens. Recount the full branch after each group and before review. Return a split to the owner at a stop. Re-estimate C.ii and C.iii separately before writing them.

Capture main before edits. First bind the threshold and all format readers while retaining today's state and recovery. Then move the state, gate, prompt, recovery projection and matching probe import together. Finish with the explicit grant rename, its code gate caller and probe access together. Each task's locked suite must pass with only that task and its predecessors. Put cross-cutting expectations in the last task that satisfies them. Declare dependencies at creation. Review, pass and finish each story on its reviewed code before starting the next story's code. A later code commit can invalidate finish.

### [recheck] PR 27 and main

PR 27 is open at 280b941. Since f1d866a it merged B and resolved discovery's conflict by keeping registered priority before runnable completion. After it lands recheck approval.dart subject owner and legacy receipt replay, engine preview and terminal refusal before the later HEAD check, graph nullable owners and runnable steps, graph_eval activation, discovery selection and lock priority, prime creator and channel arguments and test_lock repair hints. Keep the purpose-free child and purpose-bound paths distinct. Check roots without owners, explicit assignees and creator pairs against the merged command. Refresh counts, imports, captures and replay at breakdown and before build if main changes. Do not implement PR 27 here.

### [verification] Prove C.i can merge alone

Capture deterministic fixture output from merged main. Reuse matching seam_6915c8f and B projections. Compare nested key sequences, types, omissions, paths, codes, non-prose values, argv, choices, warnings, hashes and positions. Include show, ready and waiting next with and without person, parent hints, prime JSON and the 8192-byte session bound, packets, approval previews and write results. Check commands embedded in prose by review, not prose assertions.

Cover change-v1, a story without policy, older formats, two versions with different minima, renamed fields and actions, two interleaved hosts and an unrelated module reclaiming the names. Exercise omitted, empty, default-only and reversed selections, duplicate ownership, bad types, blanks, unknown levels and every patch change above through Dart, disk and setup. Test the threshold below, at and above the pin, tighter and looser settings, malformed replay, explicit grant without the acceptance guard, direct release followed by a raise, rejected approval, stale revision, configuration drift and an edited locked test. Check refusal bytes on a clean store and run check after each successful write.

Interrupt publication after the root and after one child. Compare sealed bytes before and after reads, repair and a repeat write. Cover all recovery errors above, added, missing, changed and reordered layers, empty sources, invalid entries, a changed but reproducible recipe, a complete receipt and an unrelated pending root. Keep planning_proposal, planning_release, planning_recovery, planning_review, planning_gate, guard_digest, approval and seam comparison and import suites green. Do not change a locked expectation.

In tool/compare_workflow_replay.dart select the proposal import separately for each exported snapshot by presence of modules/default/proposal_policy.dart, like the existing plan verdict probe. Read the explicit grant under its matching name on each side, retaining the comparison key hasProposalAcceptance. For the intermediate state move keep the old member until the rename lands. Keep all five state mappings and every field, including pinnedPolicy, levelSources and ownerAccepted. No missing-value fallback.

Outside tests freeze merged main's tracked store by ID and blob. Run `mise run compare-replay -- BASE BASE STORE --json` and then BASE against the candidate on identical bytes and policy sources. Require zero differences across every nonempty prefix and full graph, including ordered diagnostics, actors, positions, blockers, pins, locks, grants, seals, revisions, digests and release history. Reject missing, duplicate and unmapped rows. Report both SHAs, inventory digest, record and prefix counts and differences. Refresh on a new baseline. Run `mise run cli -- check` on the integrated store.

Use in-memory stores and one injected clock per test. Read only self-contained fixtures and shipped executable files in tests, never project records or prose. Use event barriers, unique temporary directories, absolute paths and explicit child environments and working directories. Await exit and handle closure. No sleeps, timing assertions or retries. Use generous outer hang guards only. Run the gaming check before dependency work, analysis or targeted mise tests. Full Windows, macOS and Linux suites only on CI.

## Acceptance

- Only the selected owner defines the threshold. Unrelated settings and checks work without proposal rules. Bad supplied levels fail before providers and scalar patches follow the declared rules.
- Submission, review, approval, advice and raised code risk retain the same floor and pin across restart. Direct release never counts as explicit acceptance. Invalid evidence cannot publish a decision.
- Recovery uses loaded rules and preserves sealed bytes. Only the specified failures can add source drift after the primary error. Core never reads private policy keys.
- Captured output and execution agree with main except for the listed differences. The import budget holds, old-versus-new replay has zero differences and the integrated store passes check.
- Targeted fixtures and three-platform CI pass without changing protected tests. This PR can merge without later review, approval or generation work.

## Open questions

None.

## Notes

The earlier full design is at ec23113 in p-fc48af45. This plan covers only C.i after p-b231681e. The later PRs need their own reviews and owner decisions.
