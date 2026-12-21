---
format: 3
id: "p-d0bf49b2c86dc49aeb7b1bb87ff6be87"
kind: "plan"
status: "review"
summary: "Register workflow checks, reads, schema, section validators and guidance through one module. Move plan review behind it and prove isolation with an editorial workflow."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:53Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:00Z"}
seal: {"metadata":"b63d6f23875e93e2373fc897495597369c5a9d920136b9162c3dbf306d09a2ab","structure":"b7f9d94e3de8309cb2d434e50a231a1a211ab997ede2d5823729bb20bfbdac40","Why":"b2755efec6b15b66bec7f61b83ab1bbb53ceba41eaf7f19256c08d3faae1165c","What":"80e9c407f4ff1fcacaf994e63090abaad19d0fd728659abff6088ef0409ce961","Risk":"f5d4c44c6fe29dae2c17e2be198527bfdc102dbb602277270e6d6284a7fbefd8","Plan":"afa5d7bc8f70ee579c6a26f68212dce0e592bd2aa44229bbaaa5a0b9326d011e","Design":"28709719db44119e6f344cd153817b6d2c7096044605418b472bd9927c085640","Acceptance":"ee04dcd869d0f30d10494e1a05139c0ed9919e24b99e0fd53e1f51996d3be1b1","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"b830d0b746be6964de6de1cdd0a06d32dc745654546ef154bddff5acc71522e1"}
---
# Let workflows register their own rules and guidance

## Why

A workflow for publishing an article can declare a read command, but `prime` calls its reader a reviewer and tells the editor to seek independent review. An editor cannot supply a new section grammar or explain a publication hold in `next` through the same workflow. Meanwhile changing how Dandori reviews a plan means editing the engine's list of checks. We need a way to add a rule once and use it in the writer, the history reader and the agent's briefing.

## What

Give trusted Dart callers one way to register a workflow module. Let a workflow select modules that supply checks, read steps, section validators, schema extensions and descriptions. Use it for Dandori's plan review, including the review shared with changes, and for a small editorial workflow with no Dandori review process. Keep existing default records and commands working without migration.

This is part I of the split the owner chose on item 607. It does not change the review policy, add a new approval channel, load project code or implement the story cycle. Parts II and III have separate scope below. No new default feature belongs in the engine, even while the older ones await their turn.

## Risk

Users: Owners and agents who rely on independent review, people reopening existing stores, custom workflow authors and applications running different workflows in one process.
Threats: A missing replay check can make a bad pass look valid. A shared registry can leak rules between projects. A patch can change a binding after a prompt. A description can hide an owner decision or expose project text at session start. Trust installed Dart code, not repository YAML, records or external providers.
Scale: One composition per effective workflow, hundreds of records per project and all their history events. Main at 8de3f15 tracks 167 Markdown records. A single process may keep more than one configured runner alive.
Good enough: High risk. No change to accepted default inputs, verdicts, roles, evidence, digests, lock enforcement, record history or recovery. No weaker checks for old formats. Refuse missing or ambiguous bindings before use. Never let a display hook grant permission or invoke a provider. No promise of isolation from malicious code the host compiles into its process.

## Plan

Review this proposal independently. Only the owner accepts the passing revision. After acceptance, review the breakdown and failing behavior tests before locking them. Build after the review rounds and readable store changes merge. Compare with that integrated baseline before shipping part I. Finish all three parts before the outline and story cycle in plan 3.

## Design

### [triage] Where a mistake travels

components: yes | lib/src/workflow_loader.dart:277 | The loader, codec, writer and briefing must agree on one set of bindings.
state: yes | lib/src/integrity.dart:168 | Changing the checks during replay can change the meaning of a sealed event.
concurrency: yes | lib/src/guarded_commit.dart:235 | A project can change its workflow while the owner answers a prompt.
boundary: yes | lib/src/prime.dart:233 | A custom reader currently inherits the reviewer label in agent instructions.
volume: yes | lib/src/discovery.dart:345 | Listing live work must not compile a registry or replay the project per item.
harm: yes | lib/src/checks.dart:853 | Losing the verdict check could permit acceptance with unresolved blockers.

### [context] What is coupled today

The December 21 audit used 93b0a02. Only AGENTS.md changed through 8de3f15, so its source locations still apply. In lib/src, checks.dart:520 and :853-945 put generic and default checks in one registry. workflow_loader.dart:277 and :321 extend it after parsing. graph.dart:168, integrity.dart:100, :123 and :174 and engine.dart:322 can choose it again. Adding an argument to the loader alone would leave replay on the old rules.

Review crosses several interfaces. review.dart:47-101 defines blocking findings. The live verdict at :808 and replay at :988 must use the same policy. checks.dart:417 checks duplicate verdict roles. codec.dart:1235 parses questions, checks.dart:568 blocks a pass and integrity.dart:832 rejects a locked record with blocking questions. prime.dart:20-44 and :233 assume independent review even with no review binding. The same rule list reaches plain, JSON and session output.

### [decisions] Select installed modules once

Expose an immutable WorkflowModule registration contract and its input and result types through lib/dandori.dart. Add an optional catalog of installed modules to loadWorkflow. An application can add a module without importing src files, rebuilding the bundled workflow or changing the native CLI. The stock CLI knows only shipped modules. A module is trusted code with a stable ID. A workflow document can select IDs, never paths, libraries, commands or Dart symbols. Do not extend the external plugin protocol or its grants.

Use a closed, ordered top-level `modules` list of unique IDs on the complete base document. Keep selection fixed across patches, like identity. Reject selection edits, duplicate IDs, unknown IDs and non-list values with a source and path. An explicit empty list means core alone. Omission in existing schema-v1 documents selects the historical registrations through the host's v1 compatibility profile. The shipped bundle selects the default module through that profile without changing its YAML bytes just to name it. Document explicit selection for new workflows. Never infer selection from a kind, field, check name, directory or status. No silent fallback when an explicit binding fails.

Keep the distinction between available and used. Selecting the default module makes its names available. Only a declared shape, schema key, read step or check activates its behavior. In particular a replacement v1 workflow with no review bindings gets no independent-review instruction even if it omits `modules`. The only intended output changes for existing workflows are removal of unearned review guidance and correct labels for non-review readers. Preserve the shipped workflow's outputs.

### [modules] One registration interface

A module contributes immutable tables, not a series of callbacks that edit a global registry. Register check and read-step definitions using the existing execution contracts. Keep their preparation, replay, invariant, prompt, non-negation and read option semantics. Add a read actor label and declarations for display contributions. Provide narrow public views of the item, event, bound options and validated graph data those functions need. Do not publish a mutable snapshot or private compiler as the price of writing a check. Retain the current public entry points and the configured runner's read and write behavior.

Let modules declare schema fragments by scope and key for workflow, kind, format, section, step and transition. Each fragment owns its closed child keys, types, required values, patchable leaves and decoder. Pass a bounded source node with path and location to its decoder. Store the immutable typed result under its module and scope on the compiled definition. A second validation pass can resolve references once all definitions exist. Reject a duplicate owner, even if the types agree. Core owns the envelope, graph references and existing generic constraints. A module cannot relax them, change IDs or reserve an engine event key. Use the same declarations for patch validation and compilation. Keep strict YAML limits, scalar types, source order and existing optional-leaf semantics. No branch for a particular review field in the patcher.

A section registration owns a shape ID. Its pure validator receives the compiled section, normalized body and relevant item context and returns a parsed value or a located diagnostic. Give it a locked-state validation phase after replay for rules that depend on the resulting lock state. Run the same grammar wherever the codec validates a body, including create, replace, import, decode and encode. Preserve draft recovery restrictions. Core still owns Markdown framing, required sections, normalization, hashes and seals. Never normalize or rewrite a body in a module. Unknown shapes fail at load, not when the first record arrives.

Use existing internal constructors and enum values used by test/custom_workflow_test.dart and test/review_renamed_field_test.dart as inputs to the same compiled bindings. A registered shape must also work by a new string ID without adding an enum case. Keep one validator per shape and one verdict implementation. Do not change protected tests to make the refactor easier.

### [interactions] From a document to a command

In configuration.dart, select from the complete base before applying patches. Build one frozen registration set in core then selection order. Reject duplicate module IDs in the catalog and collisions within each namespace, including core names. Reserve only selected names. A module may use an absent module's check name. Keep the existing rules against external handlers shadowing selected checks. Resolve the same set in compileWorkflowNode, compileWorkflowNodeAsync and compileWorkflowNodeForSetup. Validate local schema and references before invoking a provider. The async path still resolves granted providers before final handler checks. Setup still validates resources without starting providers.

Carry the bindings with the workflow through resolveWorkflowSkills, withReadCommands, defaultWorkflow, the CLI including help and no-store prime, MarkdownCodec, DandoriEngine, analyzeGraph, inspectRecordIntegrity and replayRecordHistory. Never replace a configured registry with a process default during a nested call. Reject an incompatible explicit registry. A manually constructed v1 workflow without bindings uses the same legacy profile at construction. Build the public default helpers with that profile at the host, not by importing default policy into the graph. Keep extension data during every workflow copy. Test both direct and configured entry points.

Keep external checks and actions outside the write lock. Keep the existing configuration reread, source hashes and snapshot comparison before publication. Module selection comes from those same guarded bytes. Freeze the installed catalog for the runner's lifetime. A change to the project selection or a patch while a prompt is open must refuse publication, not recompute the decision. Do not add a catalog hash to records or change existing policy source digests.

### [review] Move one real process

Build the shipped module outside the core registry. Move registration of reviewVerdict, reviewAdvice, distinctReviewer, noBlockingQuestions and reviewPacket there. Keep review.dart's packet, report validation, blocking matrix, decision fold and advice behind those bindings. Share the existing finding policy with code review rather than copying it. Keep the distinction between the legacy unstructured plan and later structured formats, renamed evidence fields and the shared change review. Preserve refusal codes, check order, author separation, citations, round pins, request and pass behavior, approval advice and lock effects. Keep the independent actor check separate from the actor vocabulary change in G1.

Move verdictRole parsing and uniqueness by source status into the module's transition extension, shared by both verdict consumers. Use the merged round settings as the contract. Register plan cycle configuration, submit preparation and replay through the module wherever #16 introduces them. Give shared cycle data one decoder and make it available to the existing code review consumer. Keep pinned history authoritative, including the merged legacy treatment of unpinned events. No cycle names, round defaults, exceptions to exact evidence keys or special patch paths in generic code. If #16 still requires any of those, resolve the conflict before building rather than entrench it here.

Register openQuestions as the first shipped section validator. Move its grammar out of the codec switch and its locked-state rule out of replay. Preserve `None.`, blocking and nonblocking rows, the current section lookup, the packet's question data, states.blocking_questions at the gate and digests.blocking_questions on locked history. Do not assume every reviewer uses questions.

The shipped module also owns the registration table for the existing code, proposal and test-lock handlers. Reuse those handlers unchanged. Moving their names together prevents an explicit core-only workflow from seeing them. This is not a claim that their internal policies, schema or graph calls have moved. Keep those existing consumers confined to the compatibility and default configuration, never the explicit core-only path. Use the same composition point to supply old policy-dependent projections only to that configuration. Do not put an `if default` branch in graph execution or duplicate the handlers. Part II replaces the remaining direct policy reads and graph rules. Part III replaces release handling.

### [guidance] Descriptions cannot make decisions

Give bound checks and read steps a pure describe hook for show, next, waiting-parent guidance and prime. A registration declares its targets and output keys. The input identifies the target, compiled binding and selected item or parent, current replay view, selected read or transition if any, and already computed guidance. Allow a workflow-wide prime rule without an item. Call each applicable binding once per target and item in declaration order. Do not run transition preparation or fetch external data to describe it.

In discovery.dart attach item fields in buildItemPayload for show and the selected next item. Attach parent fields in buildWaitingParentGuidanceDetails. In prime.dart project read metadata in _projectLiveItem and collect rules for _formatPrimeResult and _renderSessionBrief, including absent and empty stores. Emit new module fields under `extensions` keyed by module ID on the item, waiting row or prime next object. Omit empty maps. Render corresponding plain fields as escaped, labeled values in registration order. Never splice module text into an executable command. Keep existing default wire keys and positions unchanged. Session mode receives only safe registered rule IDs and the existing compact data, never arbitrary descriptions or record prose.

Reject duplicate output slots for the same target and module at registration. Allow only declared JSON values within existing serialization limits. A thrown hook, undeclared key or invalid result fails the read with a diagnostic naming the module and target, not a partial briefing. Preserve the session fallback. Core chooses readiness, grouping, permissions, required inputs, command and argv before projection. A description cannot overwrite these or other core fields. The actor label on a read comes from its registration, not a field returned by a hook. Require a nonblank label for new reads. Both shipped packet reads declare reviewer.

Contribute seek_independent_review once, at its existing position, when a bound check requires independent review. Mark the shipped distinct-author check and other shipped checks that actually enforce that obligation in their registrations. Derive the rule from compiled use, not the presence of live items, the module ID or a command called review. Preserve all unrelated rule IDs and order. The rule and label apply consistently to plain and JSON output, and the same rule IDs feed the bounded session brief.

### [state] Replay is the compatibility contract

The module owns its private per-record replay values. Allocate fresh state per replay, never per registration. Keep the existing event sequence and transition matching, validate each event with its bound checks in order and run the locked-section phase only where the old final-state check ran. Preserve the order and location of failures. Keep preview, live preparation, replay, graph inspection and approval prompts on the same definitions. Never synthesize a pass or rerun a provider during replay. No migration, rewritten history, new digest input or change to a pending release.

### [coverage] What each part owns

Part I closes A5 and B5. It takes the registry portion of A1, the plan and shared extension portion of A11 and the openQuestions portion of E1. Those are needed to prove that a real check, schema key and validator can leave the engine together. The audit's P1, P3 and P4 are not all closed by this PR.

Part II owns the rest of A1's policy work, A2, A3, A4, A6, A10, B1, B2 and B3. Move code review, CI evidence, approval revalidation, proposal policy, test locks and the remaining guidance behind the same interface. Take A8, A9, the related A11 fields, D1 and D4 with them because their loader and graph rules would otherwise enforce policy before the selected checks run. Part III owns C1 through C5 and the remaining release fields of A11. It separates generic guarded batches and recovery from rated Work, generated tasks and the release receipt. Keep the existing event and recovery contract in both follow-ups.

Leave E2 and G1 to separate vocabulary changes, D2 and D3 to suite matching and wording changes, the rest of E1 and E3, E4 and E6 to format and reference changes, and F1 through F5 to separate CLI, layout and identifier changes. D2 remains blocking for non-Dart suite retirement. #17 addresses only part of F2. These are separate quick changes, not promises of this plan. No new feature may expand any of these exceptions.

### [integration] Build on the merged behavior

Plan against 8de3f15. #16 at cd5c36d is in flight, not the final round contract. Shared edits in lib/src are workflow.dart's StepSpec, Workflow and withReadCommands, skills.dart's resolveWorkflowSkills, workflow_loader.dart's closed key tables and _WorkflowCompiler.compile for cycle, step and reviewer validation, workflow_patches.dart's _applyOperation and code_review.dart's _reviewStepForTransition. Preserve #16's effective limits when copying definitions. Reconcile lib/workflows/default.yaml's step and evidence bindings, regenerate lib/src/default_workflow_bundle.dart from the merged inputs if needed and update docs/workflow-reference.md. Do not merge generated text by hand.

Also reconcile any subsequent #16 edits to checks.dart's defaultCheckRegistry and validateWorkflow, review.dart's runReviewPacketReadStep, prepareReviewVerdict, replayReviewVerdict and new submit hooks, engine.dart's transition staging, integrity.dart's replayRecordHistory and discovery.dart's buildWaitingParentGuidanceDetails. Preserve the amended behavior covered by test/review_cycle_settings_test.dart, test/plan_round_limit_test.dart, test/code_round_limit_test.dart, test/review_replay_test.dart and test/review_round_edge_cases_test.dart. Do not copy the draft's fixed cycle names, implicit cap, reserved roundLimit or patch exception. Verify RR-N1 through RR-N4 against the actual merge.

#17 at 0aa5c2f has only records. Expected overlap in lib/src is engine.dart's check, list, show and command dispatch with registry selection, discovery.dart's filterTreeItems and renderListPlain beside the item and parent renderers, workflow_loader.dart's reserved commands and cli.dart's host wiring. Keep the table, JSON and workflow-derived index columns. GuardedCommitSession's view and repair, MarkdownStore's path allocation, comparison_scope.dart's _isCodeReviewExcludedPath and tool/test_target.dart's checkout check are dependencies, not part I rewrites. The direct repair and generated-child collision belongs to part III. Preserve #17's index exclusion and legacy layout fixtures.

Neither order between #16 and #17 is required by this design. Integrate both before breakdown and baseline capture. Inventory their actual changed functions again. If a merge changes the contract, return for plan review. Use the upgraded writer for this branch's legacy record, follow #17's migration and reindex procedure, then check the merged store. Never resolve a record conflict by editing its seal. Keep these record moves separate from behavior changes.

### [limits] Size and cost

Estimate for part I only, not a breakdown: 16 tasks across 3 groups, 2 capabilities, workflow registration and read descriptions. Plan review is the first use of both. Allow 105 KB of handwritten code and guides, 55 KB of tests, 65 KB of generated changes and 65 KB of records. That is about 290 KB of diff and 100,000 review tokens including context. Check the actual bundle churn and migration separately before the build. Stop and return to the owner if growth reaches half again or crosses a plan limit.

Compile once per configuration. Resolve registrations by indexed lookup. Visit only bound descriptions and reuse graph replay. No extra store scans, provider calls, Git commands or per-record workflow copies. Keep the 8192-byte session limit. Document module selection, omitted versus empty lists, installed code trust, diagnostic paths and a minimal example in the workflow guide.

### [verification] Two workflows and one frozen store

Build a self-contained editorial fixture using only the public package. Load an explicit editorial module without the shipped module. Give it a workflow setting for a required desk, a section shape that parses a desk code, a check that refuses a mismatch live and on replay, and a read step labeled editor. Describe the desk on show, next, a waiting parent and prime. Exercise a ready child and a waiting parent separately. Check JSON paths, role, rule IDs, command identity, event order and refusal with no write. Check that no reviewer list, review hint, round, CI, tier, risk, triage or independent-review rule appears. Prove a default check name is available for reuse when unselected and rejected on collision. A shipped-only shape or check without its module must fail compilation. Also run an empty selection and an omitted-selection legacy workflow without review.

Run two runners interleaved with conflicting local names and different settings. Exercise patch type and scope errors, duplicate registrations, missing references, setup without providers, rejected external shadowing, workflow copies, a selection change during approval and a failing description. Check diagnostics by type, rule and path. Verify unchanged store bytes and no additional provider calls. Cover absent, empty and live prime, plain escaping, session omission and size. Use deterministic inputs, in-memory stores and event barriers. Never assert prose, source text or elapsed time.

Use self-contained default fixtures across all plan formats and change review. Cover submit, request, revise, resubmit, pass, advice, self-review, bad citations, unresolved blockers, locked questions, changed evidence, renamed fields and the merged round cap. Compare each live result with offline replay and assert exact event keys, lock maps, hashes, positions and verdict state. Keep the existing semantics replay and code-review fixtures green. Format before locking. Stop for planner review and owner grants if any protected file needs correction. Run targeted files locally and the full Windows, macOS and Linux suite only on CI.

Separately, the release operator and independent reviewer compare the same frozen store with both implementations. This is a read-only release check, never a test that opens project records. Pin the integrated pre-refactor commit and its complete tracked record inventory by full ID and blob ID. Use the same bytes and policy sources in both runs. Decode and check each whole record with its actual owner chain. Observe replayRecordHistory at every nonempty history prefix by truncating only the in-memory event list, never writing or resealing. Keep the same final fields on both sides and compare any resulting final-state diagnostics rather than treating a truncated view as a valid saved record.

Sort by ID and event position. Compare canonical values, not Dart object identities: status and positions, author pairs, previous blocked status, active and last-pass locks and review, all module state including decisions, advice, open findings, pins and release evidence, and ordered diagnostics with rule, path and field. Compare full records' revisions, seals, history, policy digests and graph outcomes too. Count records and prefixes independently from the inventory. Missing rows, unsupported state, decode errors on valid records or any unexplained difference block shipment. Report both SHAs, inventory digest, counts and differences to the reviewer. Repeat if the baseline changes. Keep real records out of committed test inputs.

## Acceptance

- A Dart caller registers the editorial workflow through the public package and runs it alongside the default without global mutations. Only selected bindings work. Missing, duplicate, malformed and shadowing bindings fail before execution.
- The editorial check and section validator reject invalid writes and invalid history. The same setting survives legal patches and workflow copies. A change during approval prevents publication.
- Show, next, waiting guidance and prime display the editorial fields without default review or risk data. A description cannot change the chosen action, impersonate an owner or inject session text.
- Independent review appears only for bound obligations. Default packet roles, prime rule order, review commands and approval behavior remain intact, including older formats and changes.
- The default module owns plan review, verdict-role validation and the open questions grammar and lock rule. A new check, read, schema key, section shape or description requires no engine edit. Review blocks any new default-specific branch in core.
- The frozen inventory and every replay prefix match the integrated baseline. The merged store passes check and the targeted fixtures and CI matrix pass without weakening protected tests.

## Open questions

None.

## Notes

The estimates are for the first independently shippable change. Parts II and III need their own plans and owner decisions.
