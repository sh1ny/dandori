---
format: 3
id: "p-a4006ff9ce317028e70d65366aa7c545"
kind: "plan"
status: "review"
summary: "Guard every record write in one place and recover interrupted releases from the committed parent without requiring multi-record transactions."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:26:03Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:26:10Z"}
seal: {"metadata":"6deaacf7b229d3e2d91ad14f607bc57c59f603a3bfea97435acf236830c7250c","structure":"8b076024fed3d6f5301c9aad9a800fd95b6ab2a8edd910bc650ac895659716cd","Why":"268d8b00d44cc11ded11bdfd147a199ddefddbc7fd4a667fa5eb46e373e61acc","What":"78aaac3492d024d09ea71536afbbb601ee5fabb500bdf34f57f6731fda4bffe2","Risk":"dc0e2fc7e5bb74efac2f69854af2811703ba9b27ebb42bce5685f49c29a43a53","Plan":"790c45ed07817452373c781965c98e75a43991a435419cb56159f40c66369c87","Design":"94b30598a2472d47616d1e9abc1e6e6790d160aadb03e92dc003e2a773ff3072","Acceptance":"6a021923687dfb9abbc65e02ae14354047f48bdd6e6317786c4ed402f3dc0d4c","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"7ab66ebcea52fd893a84401f1de8eb6febbaf1f60e37630ebdc12a3ff13260de"}
---
# One guarded commit

## Why

A person approves a change. Dandori records the approval and the IDs of three tasks, then stops after writing one task. The next writer must finish that release, not ask for approval again, invent two IDs or treat the one visible task as the whole job. Today the repair runs before the configuration check. Even a command that later refuses a changed workflow can write tasks using stale rules.

## What

Give every Dandori record mutation one guarded commit module. It owns when a decision is still valid, when the first record can be published and how an interrupted release finishes. Keep the existing root-first receipt rather than require a transaction across records. Make the same promise possible for a project that keeps its only copy in a remote store.

Do not build a backend, migration, claim system or general batch editor. Do not change workflow composition, setup, skill pins, review verdicts, comparison scope, approval policy or the record format. This is about committing Dandori records, not Git commits.

## Risk

Users: Owners approving work, agents sharing one project, CLI and embedded callers, and people reopening older Markdown checkouts on Windows, macOS and Linux.
Threats: Two cooperating writers, stale evidence after a prompt or plugin, changed configuration, invalid records, interrupted writes, lost acknowledgements and ID collisions. Trust the selected store's exclusion and single-record persistence, not a caller's cached view. A lock cannot stop an editor that ignores it; no protection against forged history, hostile administrators or media loss.
Scale: One project with hundreds of records, several pending releases and concurrent commands. A default change generates one to three tasks; custom workflows may differ. The guard sees the whole project, not just one subtree.
Good enough: High risk. Block any stale publication detectable under the contract, false success, lost or overwritten work, repeated approval or external action, unreadable valid history or unrecoverable prefix of a valid release. Visible pending work and a clear refusal until conflicting data is restored are acceptable. All-or-nothing visibility across records and exactly-once external effects are not required.

## Plan

Review this contract independently before the owner accepts it. Only then break down the work and lock failing behavior tests. Establish the existing outcomes first, move the write paths together behind the guard, then close the first-create and repair gaps and exercise interruption on both sides of publication. Keep the CLI usable with existing stores throughout. No second write path at cutover.

## Design

### [triage] Where a missed guard matters

components: yes | lib/src/engine.dart:1862 | Engine, workflow source reader, graph and store must agree on one decision.
state: yes | lib/src/release.dart:235 | A committed parent can outlive only part of its release.
concurrency: yes | lib/src/engine.dart:3654 | Other writers can act while a provider or person answers.
boundary: yes | lib/src/store.dart:874 | The disk revision check protects one replacement, not a set of records.
volume: yes | lib/src/engine.dart:4738 | A staged command compares every record and may encounter several pending roots.
harm: yes | lib/src/engine.dart:3119 | A false success can hide required work under an approved parent.

### [context] Six publications, four repair entrances

On ad90e01 the final configuration checks in lib/src/engine.dart are at 1777 and 1863 (create), 2253 (replace), 2564 (import), 3107 and 3654 (transition). Only paths that let go of the lock compare fingerprints. The helpers at 4738–4803 compare sorted IDs, revisions and ordered changed-section names, and ordered source names and content digests. Both transition paths replace a parent before creating children (3119–3125, 3832–3838). The comment about one atomic replacement does not cover those creates.

The four entrances at 1428, 2045, 2379 and 2709 call repair at 4374 before the final guard. Import also reaches it before filtering graph errors. In lib/src/store.dart:76–88 an absent store gives the caller an unlocked empty view; create locks and reloads at 809–836, after the engine decided. A different ID can appear without colliding with the proposed ID. A check on that ID alone cannot validate a decision about an empty project.

### [decisions] Commit the decision once, finish its consequences

An atomic batch would hide partial releases and simplify readers. Separate Markdown renames do not provide that guarantee. It would take a new publication index or store layout, coordinated readers and a migration, or exclude stores without transactions. It still leaves old partial releases to repair. Compensating deletes cannot unpublish an observed approval and can erase later work.

Choose write then recover. One conditional write publishes the decision. For a release that write is the parent replacement including the existing sealed receipt. Only deterministic creates named there may follow. Readers may see a prefix after interruption; writers pay for reconciliation. No rollback, second journal, new pending flag or arbitrary list of unrelated replacements. A backend with transactions may hide the prefix, but callers cannot rely on that. A future claim needing more than one independent decision needs its own design.

### [modules] One way to propose a write

DandoriEngine keeps argument parsing, actor and workflow rules, evidence preparation, candidate construction and rendering. It calls one internal operation in new:lib/src/guarded_commit.dart with the command mode (including preview and import), target context and decision logic. That logic sees a read-only graph, never a writable Snapshot. It can refuse, propose one create or expected-revision replacement with its derived release, or request one unlocked preparation and supply the continuation that uses its result and a fresh graph. No caller-supplied skip-guard flag, lock token, fingerprint or repair sequence. Preview is a mode of this operation, not a write followed by undo.

Return the existing diagnostics or the validated preview, or the actual saved record with the completed graph facts needed for parent guidance and command-specific output. Do not leak a live snapshot beyond its lock. Keep storage failures distinct from validation failures. The module alone holds the writable snapshot for engine commands, validates the projected graph, checks configuration, compares views, orders publication and reconciles prior decisions. Deleting it would put those obligations back at all six sites.

Keep Store.locked and Snapshot in lib/src/types.dart:15–24 as the adapter seam. Markdown and memory supply exclusion, enumeration, create-if-absent and revision-checked replacement; neither decides workflow validity. Keep public callers source compatible. Keep receipt derivation, inspection and digest checks together in lib/src/release.dart; give the guard either verified missing records in receipt order or a diagnostic, not unchecked maps. Reuse graph, codec and history checks. No new public plugin hook. Test the guard through its operation and the engine, receipt logic through reconstructed records, and store promises through the same operations on both adapters.

### [interactions] The guard owns the interval

1. Preserve usage and input checks. Under Store.locked load the graph, allowing an absent store only for initial root creation. Reject invalid storage and graph data before repair. Import alone may tolerate seal.unimported_edits on its resolved target, not on another record. Never derive repairs from untrusted edited generation inputs. Re-resolve after repair; a prefix must not silently switch targets. Live commands reconcile prior decisions as described below, then base all checks and staged evidence on the resulting graph.
2. If the decision stays inside one uninterrupted exclusion interval, use that view directly. Otherwise freeze the whole post-repair fingerprint before unlocking, including copies of changed lists. Run external checks, actions, async preparation, prompts and approval providers outside the lock as today. Preserve preview-specific behavior, including no live confirmation. Never retain a writable handle, hold the lock over a person or plugin, retry a handler, or reuse an answer on a new decision.
3. On return reacquire exclusion, reread configuration first, then compare the complete fresh fingerprint before accepting evidence. Include unrelated additions, removals, revisions and changed-section order; ignore enumeration order only. Do not repair a newly arrived pending release on this return path. On drift refuse with workflow.configuration_changed before store.snapshot_changed if both apply. No command write or automatic retry. Keep fresh graph checks, typed ID resolution, applicable synchronous rechecks, approval subject and checkout checks, event fields and selected edge intact.
4. Validate the entire candidate including every generated record together before publishing. Retain the immediate path's final configuration check and the staged path's check on return. Compare ordered source count, names and byte digests against the invocation's inputs; a failed reread is drift. Keep the embedded fixed-workflow case with no source reader. Configuration is sampled, not locked against arbitrary edits after the check. No unlocked gap between guard and publication. Use the supplied expected revision, or the observed edited revision for import. Preserve the final on-disk revision recheck and exclusive creation rules. Report success and compute parent guidance only after the last required write succeeds.

For an absent Markdown store, keep reads, previews and rejected preflight from initializing it. At first live create, after lazy lock acquisition and reload, require the supposed empty view still to be empty and valid under that lock. Refuse a changed view even for a different winning ID; do not silently rebase. Ensure the final configuration check runs under actual exclusion before publication, for example by moving lazy acquisition into a private Markdown write preparation step shared with create. Keep ordinary Store implementations that already exclude writers throughout the callback working. Lock and initialization metadata are not record commits.

### [state] Recovery is a separate guarded write

Before parent publication, a failed guard or failed write known not to have landed leaves no new decision or children. After publication the decision stands. Store the existing ordered child IDs and creation digests in the same event as the status change. Use that event's actor, timestamp, locked source and declared child format, not a new clock, actor or ID generator. Write children in receipt order. Stop at the first failure. A failed or uncertain acknowledgement is not success or proof of rollback: return a storage failure identifying the affected operation and direct the caller to reread before acting. Never resubmit the parent automatically.

A live mutation reaching preflight inspects all roots under exclusion. Validate receipt shape, cardinality against rated work, unique IDs within and across releases, ownership, kind and format. Reject malformed or conflicting data with a located diagnostic, not an exception or an overwrite. For pending releases, reconstruct with the existing derivation and compare each derived creation digest to its receipt. A digest describes the initial child, not today's revision: preserve a valid existing child including later edits and completed history. Never replace an occupied ID or path. Do not infer extra children from a root without a receipt.

Preflight all pending roots and their combined projected graph before any repair create, retaining only the narrow import exception. If repairs are needed, verify configuration under the same lock before the first one. Create only absent children, in graph root order then receipt order. Rebuild and validate the resulting graph before proceeding. On storage failure stop; the next live attempt starts from observed records, including any earlier successful repairs. A completed repair remains even if the requested command later fails or its own final configuration check refuses. A clean project incurs no repair writes. Never invoke release actions or approvals to repair.

No upgrade pass. Keep valid old formats, paths, seals, history, receipts and LF/CRLF handling. Older root-only and partial checkouts use this same recovery; complete records need no rewrite. As today, absence after manual deletion is indistinguishable from interruption: restore the initial task, not lost later history. If the original inputs cannot reproduce a digest, fail closed with release.digest_mismatch and restoration guidance. Keep show, list and check pending notices, next and other reads nonmutating, and preview completion checks against the actual incomplete graph.

### [stores] One project, one authority

A nontransactional remote adapter can serialize cooperating writers at the chosen backend with a project-wide exclusive session, read a consistent complete view, conditionally replace one versioned parent, then conditionally create by stable Dandori ID. Preserve committed history, seals and the receipt in that store. On disconnect resolve uncertain operations by authoritative reads before admitting a successor; a late former writer must not be able to publish. One workable implementation is a single store-side writer with a durable queue and no handoff while an outstanding write is unresolved. A lease alone is insufficient unless storage rejects stale holders at each write. Serialize backend UI changes too or prevent direct edits to managed data. Per-item version checks alone cannot protect project membership.

Require read-after-write visibility and unique IDs, not blind append or eventually consistent search. If exclusion, authoritative reads or conditional publication cannot be guaranteed, refuse writable use rather than weaken the contract. No claim that every hosted tracker already provides these primitives. No local Markdown shadow, dual writes, sync or backend switch mid-command. Prove the contract now with a nontransactional memory adapter that can persist a write and lose its reply, not live vendor calls.

### [limits] Pay for the project once per view

Reuse the loaded view for synchronous work. Freeze a sorted fingerprint only across a lock gap. Index receipt ownership and missing IDs once per view; derive once per pending root, not once per missing child. Validate repairs together, not a full project reload per child. One parent publication and one create per missing child, no rewrite of present records and no unbounded retry loop. Do not promise protection from noncooperating disk changes after sampling or durability beyond the store's individual write guarantee.

### [verification] Observe decisions and durable prefixes

Drive a table through the engine with self-contained fixtures for immediate and staged create, replace, import, immediate and staged transitions. Enumerate shipped mutating action and kind combinations from the executing workflow with valid source-state fixtures so a new route cannot silently miss coverage. Include a renamed custom workflow, both direct pass and owner-approved releases, async prepare alone, plugin check/action, terminal and provider approval. For each live route show a valid write, then change source bytes at the guard and require refusal with zero command writes. Exercise source rename, reorder, addition, removal and read failure. Check preview and failed validation leave records untouched in clean stores. Assert output codes, IDs, revisions, warnings, extra data and parent hints, not source text.

Use event barriers and a recording memory store. Assert exclusion at each write, no exclusion during external work and one call per action. Across staged create and transition separately vary membership, unrelated revision, changed names alone and their order; reorder rows as a passing control. Include simultaneous configuration drift, a newly pending root, stale target, occupied create and two contenders. Check refusal preserves the winner and never replays evidence. Cover import of one edited target versus unrelated corruption, also with pending work. For each of the four entrances prove repair precedes the requested decision, drift blocks repair, and later refusal does not undo a completed repair.

Extend the outcomes in test/planning_recovery_test.dart and test/release_recovery_extra_test.dart with new fixtures. Interrupt before and after each parent and child write, including lost final acknowledgement and interruption during repair. Reopen from persisted rows alone, run reads and previews, then two live attempts. Compare IDs, bytes, history and write counts against uninterrupted execution. Include multiple roots, a progressed sibling, missing middle child, wrong parent, duplicate ID, malformed receipt, digest mismatch, invalid occupied path and older records without receipts. Assert no valid root is repaired ahead of a known invalid pending root.

Keep a small real Markdown lock and restart set including test/store_fixes_test.dart's same-ID race plus a different-ID first writer, LF/CRLF and late stale replacement. Use unique temporary directories, absolute paths and explicit child environments and working directories. Await readiness, exit and handle closure before reuse or cleanup. One injected clock throughout each test, no sleeps, timing gates or retries; real minutes only as an outer hang guard. Use test-tree fixtures and shipped executable inputs only, never repository prose or live plans. Run targeted mise tests locally and the full suite only in Windows, macOS and Linux CI.

## Acceptance

- Every record-writing command uses the same guard, including custom transitions and recovery. No command branch independently locks to publish, compares snapshots or writes children.
- The command matrix proves existing successful results, preview and read behavior, import rules, approval checks, diagnostics and exit codes remain intact except for the explicit stale first-create, unsafe repair and uncertain-write cases above.
- Configuration drift blocks both repair and requested publication at their respective checks. A changed staged view or a competing first create cannot publish stale work. One uninterrupted lock needs no second snapshot comparison.
- Each interrupted release converges on the original receipt without duplicate events, repeated external work or overwriting present records. Invalid recovery data stops the command with a diagnostic. Completed repairs survive later refusal.
- Existing valid stores require no migration. Markdown and a nontransactional memory store demonstrate the same observable publication and recovery rules, including a lost reply. No backend transaction or local mirror is required.
- Targeted behavior tests and the three operating systems' CI pass before closure.

## Open questions

None.

## Notes

Owner acceptance ratifies visible pending releases rather than atomic visibility. Backend-specific capabilities must be demonstrated when each adapter is proposed.

Owner decision 570 runs review verdict and comparison scope in parallel. Shared behavior is the prepared evidence passed back to the engine; leave lib/src/code_review.dart and lib/src/review.dart to that plan. Coordinate only if its engine call sites move. No setup.dart or companion-pin work.
