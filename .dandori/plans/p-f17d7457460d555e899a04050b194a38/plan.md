---
format: 3
id: "p-f17d7457460d555e899a04050b194a38"
kind: "plan"
status: "review"
summary: "Port read-only Git evidence from Specwright, bind locked tests to tasks and let CI skip only verified open-task suites."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:16:09Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:16:17Z"}
seal: {"metadata":"277f859e3959be3c24a916a41c3abc092c7ce1869955b454d9cea4d90208fa44","structure":"a6dcbf7f036c3b57b9e7a230a3638d716b897af10ff28cc867295e1d83ddc36c","Why":"f7881a8f42835b927245d483e5e48bf15a678369edc82f1ac20849ca2bd94f47","What":"d531861e3836ab6f64f81c7f8509303dfc41976994b0a8f558fb089e1a966a65","Risk":"63c216acce3afe18565ebf7a1c71a7d3fe22189ca895683cb7798200059feba6","Plan":"9287db44c3f8e2fc287bdc2f948c0fd1bcac67690252c01a029ab951df3d1b05","Design":"f21881e896f1e8ca40471e76783ca70b69defb1ec715c7f11ae6ed56572eb42b","Acceptance":"fb02e68bf62263bb16ed0af210b58c3a425fee58dd0d6d07937b7ff4d0701ffc","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"aa8642febaed68f9f0dc341fe36d9277766577fd44975ce8aa57686b4509c25b"}
---
# Git version control, ported from Specwright

## Why

A reviewer needs the exact code the implementer submitted. A planner needs to commit a failing test without turning every unrelated CI run red. Both decisions depend on what was committed, but only the second depends on which task owns a file. Today the Git reader can silently lose the last path of a truncated tree listing, and CI runs every file because it has no way to connect a story's locked files to individual tasks.

## What

Port the read-only part of [Specwright](https://github.com/sh1ny/specwright) that Dandori uses. Keep one interface for committed evidence, including checkout identity in CI. Keep Git out of workflow policy. Give the planner a way to bind a locked path to a task. In Dandori's own CI, omit a test suite only when the checked-out store proves that its task is open. Explain every omission.

Show reviewers how to submit their reports. Do not change what counts as reviewed code. No branch management, remote operations on the user's repository, new tracker, scheduler, jj or GitButler implementation.

## Risk

Users: Open-source maintainers, planners, implementers and reviewers using a local Git checkout or linked worktree, and Dandori's Windows, Linux and macOS CI jobs including detached PR merges.
Threats: Wrong repository or executable, incomplete reads, moving HEAD, stale approvals and accidentally hiding a real regression. Trust the installed Git, local machine and repository administration, the planner's assignment of whole test files, the CI checkout and reported run identity. No sandbox for hostile Git installations, forged histories or a contributor who controls CI itself.
Scale: One checkout per invocation, hundreds of records and test suites, thousands of tracked paths and ordinary source diffs. The default lock allows 128 files, 2 MiB each and 16 MiB total per unit. CI must work with a shallow checkout and no access to the original lock commit.
Good enough: Never change the user's index, files, branches, refs or history through version control, never push or contact a remote there, never treat a failed read as evidence, and never silently lose a runnable test. Ordinary Dandori record writes remain explicit. Block wrong verdicts, missing tests, broken replay and unsafe side effects, not hypothetical enterprise scale or proof that a human actually ran a test.

## Plan

Astra proposes; Opus 5.5 reviews independently; only the owner accepts the passing revision. No breakdown or code before acceptance. Then use the CLI and `next`, lock Astra's failing behavior tests before implementation, have Gemini 4 Neon implement and Opus review the code. Astra takes over if a fourth code round is needed.

Land the store-aware runner and lock association together early. Until that runner is in the checkout, expect the old CI to run even the planner's red tests. Use one task per locked unit where necessary during bootstrap, not a temporary tag filter or an edited receipt. Publish test and lock commits together after locking the test commit. Commit task completion before seeking green closure evidence. Check the real store separately before and after cutover, never from a test.

## Design

### [triage] Where an incorrect read matters

components: yes | lib/src/configuration.dart:23 | Review, lock checks, the native CLI and CI need the same committed facts.
state: yes | lib/src/test_lock.dart:32 | The sealed manifest lacks the task responsible for a path.
concurrency: yes | lib/src/engine.dart:3609 | Checkout and store state can move during reads or an owner prompt.
boundary: yes | lib/src/git_comparison.dart:105 | Tool selection, process output and repository paths cross an operating system boundary.
volume: yes | lib/src/code_review.dart:357 | Each comparison reads two trees and the changed blobs.
harm: yes | tool/test_target.dart:8 | Skipping the wrong suite can turn a regression into a green run.

### [context] Two different views of the same commit

At c29cc82, `lib/src/cli.dart` supplies `gitComparison(rootPath)` to workflow loading. `LocalGitComparisonSource` already reads committed objects rather than a working diff. Its `ls-tree` loop processes only NUL-terminated entries, overwrites duplicate names and can cache sizes before it knows the inventory is complete. Specwright distinguishes a complete empty inventory from a broken read. Use that distinction without taking its write commands.

`lib/workflows/default.yaml` puts test locks on stories and changes, not tasks. `lib/src/test_lock.dart` accepts a path and optional pending line, then seals file metadata. The graph knows direct children, including generated change tasks. Neither child order, red evidence, Notes nor a tag identifies which child owns a particular file. `tool/test_target.dart` currently turns guarded `all` into bare `dart test`. A declared pending marker is permission for one exact deletion, not permission to skip.

### [decisions] Port the evidence reader, not a second CLI

Use Specwright `cli/lib/src/vcs` at fbb3cc40009c6c4138b27ed4ac26282551a0cc62. Adapt `git_backend.dart`'s `checkRead`, `readInventory`, bounded failure reporting and verified HEAD lookup; `git_common.dart`'s checked execution and three-way `gitAncestor`; the physical root check from `probe.dart`; and strict name versus display decoding from `codec.dart`. Adapt these routines to Dandori's launcher, errors and tree grammar. Keep Dandori's object, mode, size and ordered parent reads. This is a source port, not a dependency on `sw`.

Mark each copied or adapted region at the copy site with Specwright, upstream link, file, revision and local changes. Preserve its complete MIT notice (Copyright (c) 2026 Nikolay Bochev, permission and disclaimer) with copied source and in distributed third-party notices. List the project, link, revision and affected files there. Verify attribution by review, not a prose test. No copied workflow or skill text.

No dirty status, porcelain rename pairing, main-branch guessing, OpenSpec change branch conventions (`change_branch.dart`), shell plans (`plan.dart`), `sw` options or JSON protocol (`args.dart`, `document.dart`): no caller needs them, and Dandori already has strict input and diagnostics. No staging, committing, switching, creating or deleting branches or worktrees, merging, resetting, rewriting, fetch, pull, push, remote credentials, release automation or undo. Not even on a branch Dandori thinks it owns. Per-story branches and shared-branch `tree_changed` belong to parallel stories. Leave generated files in diffs and size signals for now: the bundled workflow is executable and excluding it safely needs a separate policy for checking generated content and reconstructing old packets.

### [modules] One place to ask what was committed

Keep `ComparisonSource` and `gitComparison(root)` as the seam. Do not add a parallel VCS facade or expose a command runner. Bind a source to one project root. Its asynchronous reads return a fresh `head()`, ordered `parents(commit)`, `isAncestor(a,b)` including equality, immutable `tree(commit)` mapping exact repository-relative names to mode and object, `blobSize(object)` in bytes and immutable raw `blob(object)`. No branch, settings session, shell syntax or caller-managed probe. On unavailable or malformed evidence throw a bounded `FormatException` with operation and repair context, never a partial value. Keep the existing public types, full lowercase 40- or 64-hex identities and injection through configuration, engine and check contexts. Only the composition point chooses Git. In-memory trees exercise the same interface now. A later colocated jj adapter can resolve the committed bookmark tip and a GitButler adapter the relevant committed stack tip, or refuse ambiguity, then serve the same Git-compatible objects without making callers interpret working copies or virtual branches. No auto-detection or backend settings now.

Keep raw process execution, framing, validation, caching and Git-specific errors private to the Git module. Put test assignment and effective expectations in the existing lock module; callers use validated graph membership and replay state, never parse history themselves. Give `tool/test_target.dart` one selection operation taking a checked graph, committed file facts and discovered suites and returning sorted run paths and explained skips or diagnostics, with no child launch on failure. Keep the filesystem, workflow loading and process launch outside that decision. The tool owns this project's Dart suite convention; neither the generic engine nor the Git adapter knows about `*_test.dart`. Exercise each through the interfaces below.

### [interactions] Preserve the evidence chain

Route every project repository read through that source. In `lib/src/code_review.dart` this covers fixed-base and round comparisons, submission HEAD and ancestry, packet reconstruction by pinned commits, verdict and later same-tree checks, candidate acceptance and finish. Keep the engine's post-confirmation HEAD recheck. Keep direct CI ancestry and equal reviewed trees; for PR merges also require the distinct tested merge, the claimed head as second parent and matching head and merge trees. Keep the current distinction between a pinned historical read and a live checkout check. A code push can still invalidate a verdict; a record-only commit need not.

Do not move filtering or hashing into Git. Return the complete tree. Preserve the exact `.dandori/plans/` and `.dandori/.lock` exclusions in review, sorted path/mode/object digests, old/new change manifests, line and EOF handling, opaque changes, raises and locked-file size allowances. `lib/src/test_lock.dart` uses the same source for lock HEAD before and after, modes, sizes, raw hashes, exact marker removal, replacement grants including source-commit recovery, correction packets and reviewed/tested proofs. Keep workflow diagnostics and refusal semantics. No Git under a store lock: prepare from a snapshot, read outside, repeat required freshness checks, revalidate revisions, membership and configuration before one write. Replay, `check`, browsing and workflows not requiring evidence need no Git executable.

Replace `.github/workflows/ci.yml`'s shell `git rev-parse HEAD` with a call to the same adapter after dependencies are available. Feed the actual checked-out commit to `tool/ci_identity.dart`, preserving the summary, event SHA, run, attempt and separate PR head. Use that checkout identity again at test selection, refusing a mismatch. Do not infer the checkout from the event or fetch history.

`tool/install_dev_skills.dart` is the other production shell-out. Isolate its init, remote add, pinned shallow fetch with setup-only retries and detached checkout in a development-only Git adapter using the Git module's internal process machinery, never methods on `ComparisonSource`. Accept only a fresh private temporary destination, isolate it from inherited repository overrides and parent discovery, and verify its HEAD through `gitComparison` before installation. Preserve the injected checkout function, pin check and cleanup. No setup write capability in the shipped CLI. Actions checkout provisions the job; raw Git in `test/support/git_checkout.dart` constructs independent fixtures, not product evidence.

### [reader] Complete local reads or a diagnostic

Resolve an absolute installed Git outside the checkout and current directory, ignoring empty and relative PATH entries and checking physical aliases, including Windows case and links. Launch directly with explicit cwd, argv and child environment, no shell or inherited `GIT_*` redirects. Disable replacements, optional locks, fsmonitor, prompts and lazy fetching; deny transports on evidence reads even when an older Git ignores the lazy-fetch setting. No external diff, text conversion, filters, hooks or submodule recursion. Require an actual non-bare worktree with the supplied physical root at its top level. Support linked worktrees and detached HEAD. Refuse missing Git, nested roots, unborn HEAD when requested, unknown or wrong-type objects and revision expressions. Check IDs against the repository's full object width, not just a plausible abbreviation.

Drain both pipes and await exit. Require successful status, clean stderr, no stream error and the command's exact framing. Only a clean ancestry exit 1 means false; other failures are not negative evidence. Require one complete answer for scalar reads and a matching commit followed by ordered parent IDs for the parent read. Never report incomplete shallow history as a proven root or non-ancestor; refuse history queries when completeness cannot be established. HEAD and tree reads alone must still work in shallow CI.

Frame `ls-tree -r -l -z --full-tree` on raw NULs, split once at the header tab, validate mode/type, object and size (including gitlink `-`), and reject empty, duplicate, malformed or unterminated records. Decode paths strictly and losslessly, without trimming, case folding, slash rewriting or newline conversion. Preserve spaces, tabs and valid Unicode. Do not follow links or gitlinks. Raw blob bytes have no line terminator rule; check type and length against object metadata. Publish results and cache sizes only after complete validation. Bound diagnostic excerpts to 4 KiB, escape control characters and omit environment, credentials and blob contents.

### [state] Give each locked file an unambiguous owner

Extend each `lock-tests` file input with an optional `task` containing one full direct child ID, including on helpers. For example `{"path":"test/parser_test.dart","task":"t-0123456789abcdef0123456789abcdef"}`. The planner splits suites by task when they would become ready separately. Check supplied IDs against the locked unit's actual task children, not an ID prefix or a globally resolved sibling. Reject null, malformed, missing targets, foreign and non-task references without writing. When omitted and there is exactly one task, bind that ID at lock time. Preserve unit-only locks for existing library callers with no unique child, but they confer no CI exemption and fail this project's CI if nonempty and unassigned. Teach `dandori-breakdown` to supply the mapping explicitly here.

Include the resolved ID in the sorted file entry before computing `manifestDigest`. Validate shape and digest offline and membership in the graph where children are available, including after reload. Keep absent fields absent on old receipts; do not rewrite or reseal them. Never guess an old assignment from today's only remaining child. Approved corrections replace bytes, not task ownership. Later tasks cannot inherit an old lock by appearing in the story. Keep empty sets with a reason, legacy units without a lock policy, marker rules, grant chains and proof bindings intact. A historical nonempty unassigned receipt must produce an actionable CI error, not a heuristic skip. At the inspected base there are no committed `lock-tests` events in the project store. Check that premise again before rollout; if it changes, stop for a supported migration rather than editing old records.

### [selection] Select by the tested checkout, not the branch tip

Only after `CI=true` and zero target arguments, load the checkout's project configuration and explicit root using the same workflow, Markdown store, codec, replay and graph checks as the CLI. Require this repository's store to exist and contain records. Take one consistent locked snapshot, release it before Git or test processes, and use the checkout's actual files, not a user's parent store, the PR head, a network service or a persisted cache. Treat the job checkout as isolated and immutable; compare HEAD with the published identity before and after preparation. Fail before launch on a missing, empty, unreadable, invalid or inconsistent store, including any store, workflow, replay or graph diagnostic. No partial `list` output or parsing Markdown in the runner.

Enumerate `test/` recursively for regular `*_test.dart` suites, including nested files. Match exact slash-separated project-relative paths; reject traversal, aliases, links, case collisions and ambiguous inventory. Reconcile with the tested tree so missing checked-in suites cannot disappear silently. Validate every manifest entry's assignment before filtering, including helpers and terminal units. A missing assignment or dangling task fails with unit, path and repair guidance even if another lock would run the file. Helpers remain available to imports and are not independent test targets. No tags, source scans, renames, file moves or edits.

Index claims by path. Skip only a whole suite with a live owning unit and a bound task in the initial `open` status. Use workflow status metadata; `active`, `blocked`, `done` and `dropped` do not qualify. Unlocked suites always run. If several valid claims name the same suite, run wins: a done task's tests must run even beside an open claim. For an otherwise skippable suite require an exact regular-file match in the checked-out commit to each effective lock including latest grants, mode and allowed marker deletion. Refuse missing or changed skip candidates rather than hiding new tests. Do not compare today's bytes with obsolete finished locks: their still-present suites run normally. A later legitimate retirement of a finished suite does not require resurrecting historical files. Missing suites under a current live lock fail.

Publish the checkout, sorted skipped paths with unit and task IDs, and run/skip counts to the log and job summary. Escape paths as data. Run the exact complement once, using bounded argument batches if needed on Windows. No empty argument list falling back to discovery, no green run with zero runnable suites. Propagate discovery, launch and child failures; a later successful batch cannot erase a failure. Keep local single-file, name and tag runs unchanged, including the ability to run a red file. No change to analysis, format, bundle or native build gates; red tests must compile against the agreed interface.

Records are excluded from reviewed tree equality, so an earlier green run can have skipped a now-done task. Update `dandori-closure` to require inspecting the actual run's selection summary and refusing that evidence for the unit if any of its suites were skipped. Use a fresh run after committing completion. Keep today's attested CI contract: no claim that the offline CLI can authenticate CI execution or infer it from matching blobs.

### [reports] Give the reviewer the wire shape

In `dandori-code-review` show one complete JSON example for `pass-code` or `request-code` via `--text-file`. The envelope has `id`, `revision`, `submit`, `round`, `candidate`, `reports`. Repeat the five identity fields unchanged in each report, plus `reviewer`, `person`, `agent`, `findings` and `decisions`. Explain the current revision, one-based submission event position, verdict round, full candidate and exactly one report per selected role. Use empty arrays where appropriate. No new verdict schema or independence policy. Version and repin changed skills in the workflow, regenerate the bundle and check installation through normal setup.

### [limits] Keep the work proportional to the evidence

One store load and one suite inventory per job selection, one index over claims rather than a scan per suite. Reuse committed tree metadata within the operation. Read only needed blobs, checking locked size limits first, grouping repeated object reads and never caching HEAD. No checkout copies, walks through prior commits for CI selection or permanent caches. Preserve the existing review diff limit and opaque fallback. Fail clearly rather than truncate output or omit suites at an argument limit. The supported test unit is a file, not a named case or a transitive import.

### [verification] Observe decisions, not implementation text

Use in-memory trees and stores for comparisons, membership, replay, selection and faults. Exercise the same source contract with a small real Git fixture and the in-memory adapter. Through the CLI compare submitted and reconstructed packets, digests, verdicts, grants and direct and PR closure. Inject partial reads and moved state at explicit barriers. Exercise the real runner with self-contained failing and passing fixture suites, including a failure in an early batch. Assert selected paths, child results and work counts, not durations. On CI verify all three operating systems, checkout identity, skill installation and bundle consistency.

Tests use only self-contained fixtures in the test tree or shipped executable inputs and output, never actual plans, prose or another checkout. Skill checks run only in CI and check behavior, not wording. Use one unique temp directory per integration test, explicit absolute paths, cwd and child environments. Await readiness, both streams, child exits and handle closure before cleanup. Use one injected clock per test, event-driven faults and only a generous minutes-long outer hang guard. No sleeps, timing thresholds, shared process changes or retries for green. Run only targeted mise tests locally; full runs only on CI.

## Acceptance

- A Git checkout, linked worktree and detached PR merge give the correct committed HEAD, ordered parents, ancestry, modes, sizes and bytes despite dirty staged and unstaged files. No repository mutation, remote contact, repository-local executable or external driver. The development installer still verifies its pinned private checkout without writing into the project repository through Git.
- Missing tools, wrong roots, invalid IDs or types, incomplete history, malformed or truncated inventories, invalid UTF-8 names, bad blob length, stderr and interrupted streams cannot produce a successful partial result. Empty trees, valid unusual names, binary content and a real negative ancestry answer remain distinguishable.
- Existing valid comparisons retain exact digests, packet contents, exclusions, signals, approval checks, test proofs and direct and PR finish behavior. Moving checkout, store or configuration at a required recheck blocks the write. Replay and non-VCS commands work without Git. Source attribution and the full MIT terms accompany the port.
- A planner can lock different files to different children of one story or released change. Reload, a later child and an approved correction preserve the original association. Bad references and tampered bindings fail. Old receipts replay without migration; a valid empty manifest skips nothing.
- In a mixed checkout only open-task suites with verified locks are omitted. An unlocked pending-tagged suite and active, blocked, dropped, done and shared done/open suites run. After committing task completion the formerly omitted failing suite makes CI red without changing a tag. Local targeted runs still execute it while open.
- An unreadable or invalid store, orphan lock, missing live suite, altered skip candidate, checkout mismatch or empty run fails loudly. CI reports exact skips against the actual tested SHA on each platform. A failing batch fails the job. No selection step needs the original lock commit or a network call.
- Reviewers can submit a complete round from the shipped skill without consulting test helpers. Changed skill pins and the bundle agree. Closure guidance distinguishes a matching tree from a run that actually included the unit's suites.

## Open questions

None.

## Notes

The Git port follows owner decision 568. Store-based CI selection follows decision 574. The reviewer envelope addresses the first live planning-build review. Generated-file policy, shared-branch isolation and alternate backends remain separate decisions.
