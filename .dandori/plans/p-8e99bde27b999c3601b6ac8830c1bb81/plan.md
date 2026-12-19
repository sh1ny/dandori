---
format: 3
id: "p-8e99bde27b999c3601b6ac8830c1bb81"
kind: "plan"
status: "review"
summary: "Review small changes without a story, require owner acceptance above low risk, design modules before implementation and verify locked tests against committed code."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:24:38Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T17:24:45Z"}
seal: {"metadata":"1d4c0d83b7388a46b6a4b1bafd56e980d3d7b758e0925647f552178602a6b978","structure":"50af89a321879adff64eeb20e82182a0216142fdba47b1e5b1464989cfe6dd8a","Why":"4893a5f6d1c9d6bb637547365250c9789e1ac40a70245d8e98528621dbe5c406","What":"7f317afbd57b876a18eee6dd0179f3a6b2e38b2552890ff385b1a13ea6f52236","Risk":"3dc2262505faa25e38be782d1dfe11e6b55bc6c5765875309b6c6a52378a1e02","Plan":"1b4119950685b265a781549c13e7f56d0595210fa82ed8ece75bf2c78a728ce2","Design":"f7855845c8ad5fff73ed76c7e49880571af9236a39658b6498ed2ca3475c7be6","Acceptance":"565199a536a3845043b8b5421ff827951398350b5fbb050901b66e9d3394c965","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"bba7466101c3713f11ceb34400a114a087e65cb90c73ed1ee9460105b559f290"}
---
# Small changes, module design and locked tests

## Why

A one-line fix can go straight under a plan as a task. That saves writing a story but also skips the step that checks the code. Writing a story just to get that check repeats the description of the fix. Give the fix one record that serves both purposes.

Two things should be clear before anyone starts coding: what a caller will have to know, and which tests the implementer may not change. Today a planner can list files without answering the first question. A reviewer has to answer the second by finding the original test commit and inspecting the diff by hand.

## What

Add a `change` alongside `plan` in the default workflow. Review a short proposal for one to three direct tasks. A low-risk pass releases it without an owner decision. Above low, require owner acceptance. Review the combined code once per round and require the same CI evidence as a reviewed story.

Teach planners, reviewers and implementers to agree on module interfaces before implementation. Have the CLI lock the planner's committed tests before work starts and compare them with the code going to review. Only the owner can authorize removal of a pending marker. There is no general permission to rewrite a test.

Keep the current Git reader. No version control port, scheduler, claims, roadmap, new store or host integration. No scenario mapping, person-only task type or change to the review requirements for ordinary tasks directly under plans or epics.

## Risk

Users: Maintainers and their agents working in one local Git checkout, with a planner, independent reviewers and an owner who can answer through a configured channel.
Threats: Prevent accidental approval skips, stale decisions, unreviewed scope growth and edits hidden beside a tag removal. Trust the selected workflow, planner's file list, local Git, supplied base and actor attestations. No defense against a forged store, a lying provider or an agent deliberately posing as a person.
Scale: Hundreds of records, one active review unit at a time, one to three tasks per change, tens of locked files per unit and a few review rounds. Keep blobs in Git. History checks must work offline.
Good enough: A fresh CLI explains the next legal action and why it is required. No successful closure with an unapproved difference in a locked file in the reviewed tree. No proof of test quality, execution, authorship, intermediate edits later reverted or uncommitted work. Block wrong behavior at this scale, broken approvals, lost records and contradictions, not stylistic preferences.

## Plan

Astra writes this proposal. Opus 5.5 reviews it through dandori. Only the owner accepts the passing revision. Wait for acceptance before breakdown. Use the CLI for every record change and `next` for work selection. Astra writes failing behavior tests before Gemini 4 Neon implements. Opus 5.5 reviews the code. If a fourth round is needed, Astra takes over implementation.

Establish compatibility and the second root in fixtures first. Exercise the approval routes and file checks before switching default creation to the new formats. Break down this build under today's rules. For its existing stories record the planner's test commit and paths in Notes and check them manually through cutover, including any explicit owner permission for tag removal. Do not invent historical receipts. Check the real store separately before and after the switch.

## Design

### [triage] Where a small fix crosses existing rules

components: yes | lib/src/workflow_loader.dart:1924 | Loading, discovery, storage and review currently agree on a single root kind.
state: yes | lib/workflows/default.yaml:380 | New approval waits and test receipts must survive restart and replay.
concurrency: yes | lib/src/code_review.dart:704 | Git reads and owner prompts can finish after the store or configuration changes.
boundary: yes | lib/src/codec.dart:1386 | Root addresses, workflow declarations and approval subjects cross public interfaces.
volume: yes | lib/src/code_review.dart:571 | Test blobs and repeated comparisons can grow with the repository.
harm: yes | lib/src/store.dart:475 | Misidentifying a root can hide work or attach an approval to the wrong record.

### [context] Two reviews, one description

`plan-v3` has proposal packets, advice, locks and owner approval. `story-v2` has an assignee, completed task ratings, a comparison against Git, reviewer roles and a tested commit. A change needs both sets of rules, not a hidden story or a synthetic acceptance event. Keep the two kinds of pass distinct even though both happen on the same record.

The review code currently takes the maximum rating of completed children. That is too late to decide whether work may start. Put the intended work and its initial rating in the proposal. Check the concrete tasks against it before releasing any of them.

### [decisions] Describe the whole fix before creating work

Ship `change` with prefix `c`, format 1, an owner and an assignee (default to the owner person). Use title, summary, Scenario (problem and intended outcome), Risk (the four existing labels), Work (one to three ordered bullets), Design, Acceptance, Open questions and Notes. Each Work bullet is `rating | scope`, for example `simple | Reject an empty filter before reading the store.` Use the existing complexity scale and distinct, nonblank one-line scopes. Use the standard triage and light or full design blocks. No separate Why, Plan or breakdown review. Include every proposal field except Notes in the review and locks, including assignee identity. Keep advice and Notes distinct from authority.

The planner rates each bullet and answers the six triggers for the whole fix. Start at the maximum of the ratings and trigger minima; unsure counts as a hit. For example, three simple parser corrections with all no answers start low. One involved bullet starts at medium. A stored format change starts high even if it takes one line. Reviewers request corrections with a cited scenario rather than editing the rating. Retain the highest submitted level across withdrawals and revisions. Show the sources, not an editable numeric override.

Use the existing submit, review, request, withdraw, pass and revise rules, including author exclusion, questions, locks, return budget, diff scope and prior blockers. On pass, a rank below the configured acceptance minimum goes straight to `preparing` with the pass locks intact. Otherwise enter `passed`; only `accept` against that pass and its locks opens `preparing`. Revise only from the waiting pass, clearing locks. The default minimum is `medium`. Low has no accept command or owner receipt. Never treat a code verdict as a proposal pass.

In preparing, create one normal format 2 task per bullet, in any order. Match trimmed Work exactly to one unused scope, require at least its rating and include normal task triage, detail and acceptance. Keep shared criteria on the root. Reject other kinds, nested work, duplicate matches and edits that break the match. Scope and rating corrections beyond the proposal need a new proposal. Task dependencies and design addresses stay within this root. An incorrect immutable task can be abandoned with its root, not silently replaced. No activation until the complete set has been locked. Freeze membership, Work, Acceptance, links and ratings at lock; later drops still occupy their slots and cannot lower the floor.

### [modules] What callers and tests need to know

Update `dandori-plan`, `dandori-plan-review`, `dandori-breakdown` and `dandori-task-work` together. Before writing code, name the modules that change or appear, who calls them, the inputs, result, failure and ordering rules callers rely on, where behavior can vary, what stays private and which observable tests cross each interface. Prefer moving a decision behind one existing interface to making every caller repeat it. Introduce a new seam only for a real variation. A module that just forwards all the same decisions does not help.

For a low change one sentence in decisions can do it: “Keep `parseFilter` as the only entry; it returns an error for blank input, hides trimming, needs no new seam, and parser tests cover blank and nonblank strings.” For substantial work use a keyed modules block like this one. Task detail links to the relevant accepted design or supplies local differences. Use existing Design blocks, not another compulsory heading. Plan reviewers check that a caller could use and test the proposed interface. Cite a concrete failure under the existing finding rules; absence of a particular phrase is not a blocker. Implementers check the design against actual callers before editing and surface conflicts before proceeding. Record material departures in the review supplement or promote if scope changed. Code reviewers compare caller behavior and tests with that design.

For this work the workflow compiler owns policy lookup and rejects incompatible bindings. The store and codec resolve a root by ID and expose the same records to graph checks regardless of layout. Test both through load, create and lookup. A single readiness calculation over a snapshot and sealed events returns the next permitted action and reasons to both command checks and discovery. Test it through transitions and `next`, including after restart. The existing comparison seam supplies immutable trees and raw blobs to a test-manifest checker. It returns differences or a receipt, never writes records, prompts or exposes Git commands to callers. Test it with in-memory objects and a small real repository. The approval module presents a typed subject and returns a bound decision; terminal and provider tests use the same subject. Only the engine commits a revalidated result.

### [interactions] Keep policy out of the engine

Allow one or more root kinds with unique prefixes, never as children. Replace internal use of the first root with lookup by prefix and format. Keep the public singular lookup for single-root workflows; report ambiguity rather than silently selecting the first. Keep `.dandori/plans/<root-id>/plan.md` for every root, including `c-...`, and existing child directories. No new diff exclusion. Check folder, ID, kind and parent together. Extend design references, owner inheritance, graph order, prefix resolution, list, `--plan` scope and `next` to either root. Distinguish permission to add a child from permission to activate it and from validity of children already there.

Use optional, closed schema-1 declarations for the rated work list, child matching and bounds, acceptance minimum by level ID, task-release steps, review context, file policy and approval purpose. Bind by format, role, section and transition IDs. Wire immutable public values, loader, ordered patches, handler registry, replay, generated help and both CLI builds together. Reject unknown or duplicate IDs, bad ranks or bounds, impossible role combinations, missing exits, unsafe paths and unbounded loops at load. Pin the applicable policy at first submission for changes and at file lock for stories. A patch must not lower an in-flight requirement. Refuse incompatible drift with a restoration hint. No kind, heading, command, reviewer, threshold or tag literal in engine branches.

Keep proposal and code packet histories, lock effects, findings, counters and advice sources separate by declared review purpose. Retain proposal locks through code events. Use distinct steps for proposal review and code review. Bind code context to the root's own Scenario, Risk and Acceptance for changes, the story and its plan for stories. Update submission, reviewer and closure skills, versions, digests and step bindings. Show the actual actor, command, revision, level sources, missing tasks, file differences, approval purpose, roles and CI requirements as applicable in plain and JSON guidance. Reads do not dispatch or approve anything.

### [state] Release work and handle a later raise

`lock-tests` takes the preparing change to `ready` or `awaiting-acceptance`. Compute the maximum of the proposal floor and every task's triage and complexity, including any later dropped work. A completed owner acceptance covers this same locked proposal at any higher level. If a previously low proposal now needs it, pause before activation. Show the higher level and task evidence. Owner `accept` releases the exact frozen set to ready. No open, blocked or resumed child can bypass this wait. Owner drop with reason and no live children remains available at every live step; allow dropping live tasks to get there.

From ready, use the reviewed story cycle on the root itself: at least one done task, all others done or dropped, one fixed base and a single cumulative candidate. The assignee submits. Keep the implementer and task finishers out of the reviewer pool. Use the same mandatory correctness role, medium simplicity and adversarial roles, high security and performance roles, optional choices, independent reports, request and pass rules, three-round handoff, withdrawal, revision and CI-checked assignee finish. Reuse the same implementations and attach roles to each relevant step in YAML. A task finish is never a code pass.

At each `submit-code` take the maximum of that floor, all earlier raises, the implementer's evidenced hits and the normal cumulative diff rules. Reviewers who discover missed risk request a correction; the implementer supplies the hit on resubmission. Require missing full detail on a trigger hit. Persist signals and any supplement even for a submission later withdrawn. Never lower on a smaller diff, drop, retry or handoff.

If a valid submission first crosses the threshold without acceptance, save the prepared submission in `awaiting-code-acceptance`, not a review round. Choose this route from validated comparison facts before committing the edge, not from caller flags. No packets, verdict or finish there. Owner `accept` rechecks the candidate and releases that submission into code review. Withdrawal to fixing is available even if HEAD moved; it discards the pending candidate, not the raise or acceptance debt. A new candidate still needs acceptance before review. Keep existing bounded return loops. A refused operation records nothing.

For either late wait, bind acceptance to the original proposal pass position and locks plus the current revision, level, frozen child scope digest and pending submission digest when present. Use a separate typed purpose from ordinary plan acceptance, whose immediately preceding pass rule stays unchanged. Show exactly what changed since pass. Record the real owner answer, never infer it from a reassignment or test exception. Once accepted do not ask again for the same scope.

### [promotion] When the fix needs a fourth task

Stop work. Use ordinary CLI operations rather than moving files or changing an ID's kind. The planner creates a draft plan naming the full source ID, reason, remaining work, existing commits, original comparison base, test locks, raises and unresolved findings in Design. The owner drops live tasks and then the change with the successor ID in the reason. Keep completed tasks and closed history in place. If interrupted, `show` both IDs and resume at the first missing action. A draft grants no right to continue. Do not run both tracks.

Review and accept the new plan normally before creating fresh work. Carry any retained code into a reviewed story against the original pre-work base, with at least the old risk and the original test expectations. Reviewers check those references and outstanding findings; do not rebaseline modified tests. No automatic transfer of approvals, passes, CI evidence or task completion. If not carrying code, revert it before starting fresh. This is a skill-guided handoff, not a multi-record transaction or automatic detection of scope growth.

### [tests] Record the planner's baseline before implementation

Create new default stories at format 3, initially preparing. Keep their usual parent, task and assignee rules. Allow editing scope and adding tasks in preparation only. Require at least one task and freeze scope at `lock-tests` as for changes, then enter the ordinary open review cycle. Block and resume restore the same permissions. Keep plans 1–3, stories 1–2, epics 1 and tasks 1–2 on their original formats. New tasks obey their actual parent's gates. No lock is inferred from old text. A workflow without this policy needs neither test files nor Git for it.

After writing failing tests, the planner commits them and runs `lock-tests ID --revision REV --person PERSON [--agent AGENT] --text-file FILE` as the unit's author. Use strict JSON with `commit` (full current HEAD), `paths` (unique project-relative files) and `red` (nonblank command and observed failing behavior). The planner lists every protected test and helper for that unit; include shared files again where needed. For work with no applicable locked files allow only an explicit empty list with `reason` instead of `red`. Show this exception prominently to reviewers. Omission, null and a missing file are not empty declarations. The CLI checks evidence shape, not whether the planner ran the command or named every file. The planner and reviewer check completeness. No second lock, replacement list or implicit reset on a fix.

Use the existing comparison source to read the specified commit. Require it to be an ancestor of or equal to each candidate. Keep the review base separately at or before the lock commit so the normal diff can include planner tests. Store a protected, ordered manifest on the review unit: policy identity, actor, commit, evidence, child scope digest and for each path its regular file mode, byte length and SHA-256 of exact Git blob bytes. Use stable path order and the existing canonical digest convention for the manifest. No working tree reads, newline normalization, Git filters or source copies in history.

At submission check every entry, including paths absent from the diff. Refuse a missing, moved, unreadable, mode-changed or unequal file unless it matches the precise exception below. Report expected and observed identity per failure and a repair. Permit additional files. Bind the result and active exceptions to the submission and packet. Recheck at `pass-code` and `finish` against the current reviewed tree and at finish against the tested tree as well. Reuse a verified identical tree result within a command. Keep the existing HEAD, ancestry, PR merge and successful CI checks. A changed tree after pass still needs revision and review. A failed comparison never consumes a round.

### [exceptions] Authorize one exact deletion

An owner can preapprove a pending marker removal after lock and before submission, including while fixing. Run `approve-test ID --revision REV --person OWNER --reason REASON --text-file FILE` with one strict JSON `path` and a one-based `line`. The CLI reads the original locked blob and computes the only permitted result. Default to the exact standalone UTF-8 line `@Tags(['pending'])` with no indentation, suffix or extra tags. Require exactly one such line at that position. Delete that line and its own LF or CRLF, or just its bytes at EOF. Preserve every other byte, including blank lines and final newline elsewhere. Refuse unknown paths, duplicate grants and any broader edit. Never edit the file for the user.

Present the path, removed line, reason and both digests. Require owner with no agent, typed terminal by default or an explicitly configured approval provider. Bind the typed subject to workflow, transition, purpose, full ID, owner, revision, lock event and manifest digest, path, mode, line, old and computed new digests and reason. Seal the exact subject, channel, attestation and decision reference in a protected event. No free-text consent, wildcard, caller-provided digest or approval by a normal action. Use the same channel and stale-answer checks for late acceptance. Do not pretend a story has a proposal pass to satisfy an approval handler.

The grant allows only that before-to-after pair for that unit through retries. Require the marker gone by code pass for marked files, whether or not a grant exists. An unchanged marked file may enter review but cannot pass. Withdraw before changing a submitted candidate. To fix an unrelated mismatch restore the locked bytes; if the test itself is wrong stop and return to the planner and owner for replacement work, not an override. The CLI checks literal bytes, not language semantics or other ways to disable tests.

### [limits] Keep checks bounded and recoverable

Default to at most 128 paths per unit, 2 MiB per blob and 16 MiB total, checked before unbounded reads. Require valid UTF-8 slash paths below the configured `test/` directory. Reject absolute or drive paths, backslashes, controls, empty, dot and parent segments, duplicates, links, submodules and non-regular entries. Resolve exact names in Git trees, never through the host filesystem. Limit the marker check to text. Refuse missing objects and excessive inputs without partial results. Hash each distinct needed blob once per command. Use the existing bounded review loops and a separate bounded approval loop for grants.

Capture a snapshot, release the store lock for Git or owner interaction, then recheck observed HEAD, membership, revisions, configuration and prerequisites before one conditional write. Git and the store have no common transaction. A receipt names observed objects, not a promise about the next checkout. Refusal, cancellation, stale input, preview or failed persistence writes nothing. Preview never prompts or seeks an external decision. Offline replay verifies event order, frozen scope, maxima, destinations, manifest structure, exception bindings, comparison receipts and actual channels without Git or a provider. It does not claim to reconstruct missing blobs.

### [verification] Exercise the decisions through public commands

Use self-contained in-memory records, comparison objects and injected approvals for most cases. Check refusal leaves the revision and history unchanged. Use a small temporary Git fixture for raw bytes, file modes, ancestry and record-only descendants. Keep real terminal pipe coverage. Synchronize on events, not sleeps. Use one injected clock per test. No test reads project plans or prose. Exercise installed skill behavior only on CI, never wording. Run targeted mise checks locally and the full suite only on Windows, macOS and Linux CI.

Exercise a renamed second root with different bounds, level IDs, threshold, marker and section names through the native CLI. Keep the existing independent workflow without these features running. Check a fresh process at each owner wait and after withdrawal, handoff and pass. Verify the same actions and refusals in plain and JSON output.

## Acceptance

- A change and a plan coexist, list and resolve by prefix with the right owner, children and design links. Reject zero or four work bullets, an epic, a story, a nested task, cross-root links and a duplicate or unmatched task. One and three matching tasks work. Missing work, a fourth task and post-lock scope edits cannot reach implementation.
- An independent low pass locks the proposal and permits preparation with no owner acceptance. A blocker or open blocking question prevents pass. An involved bullet, a trigger or an unsure answer reaching medium or higher requires the owner's acceptance before preparation. An agent, wrong owner, stale answer or unrelated receipt cannot satisfy it.
- A higher child rating pauses a low change before any start. A cumulative diff crossing the threshold pauses before code review. Acceptance releases the right frozen subject. Withdrawal and a smaller retry cannot erase the debt. An already accepted change gains reviewers without another acceptance. Proposal and code pass positions cannot substitute for one another.
- All-dropped or live children prevent submission. A single combined change review enforces the story roster, self-review exclusions, supplements, blocker decisions, third-round handoff, matching tested tree and successful CI. Neither the last task nor a proposal pass permits finish. Promotion preserves the old record and requires a separately reviewed and accepted plan.
- Before implementation a planner can explain a small fix in one design line and a large plan by module, caller contract, seam, hidden behavior and observable test. Independent review catches a concrete missing failure contract. Task handoff preserves the agreed design. Verify skill behavior on CI without asserting prose.
- New stories and changes cannot start work without an author lock for the complete task set. Empty manifests require a visible reason. A second lock, unsafe path, duplicate, unavailable commit, unrelated candidate, oversized file or excessive total fails without mutation. Old live records still complete under their own rules without migration.
- Unchanged locked files and extra tests pass the file check. An edit, rename, deletion, mode change, link, different newline or changed helper blocks submission. Drift after submission or pass blocks the next gate. A matching reviewed and tested tree closes with the recorded manifest and CI evidence.
- Only the owner can approve the exact pending-line deletion. Exercise LF, CRLF and EOF. Reject an unapproved deletion, extra blank-line edit, wrong position, repeated marker, added skip, other path, stale subject or reused foreign decision. A remaining marker prevents pass. The original manifest and decision remain visible after restart.
- A concurrent store, configuration or HEAD change, denial, preview or failed write cannot leave a partial decision. Replay rejects altered scope, raises, approvals or comparison bindings offline. A renamed and patched workflow changes the policy without Dart changes. A workflow omitting it still works. The real store checks unchanged at cutover.

## Open questions

None.

## Notes

The owner chose the one-to-three task limit and acceptance above level one. The work list, late approval waits, scope of each test manifest and exact deletion rule are design choices for review.
