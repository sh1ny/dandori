---
format: 3
id: "p-677fe677b6d6b14a3ef26401c343ea39"
kind: "plan"
status: "review"
summary: "Apply code verdicts identically live and offline, and centralize comparison scope for review, test locks, finish and CI."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:25:39Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:25:44Z"}
seal: {"metadata":"1597d41c5b0c4ac57f2da6c3919813b96d8c3fc394c35a5f0f7f0f369d2ba2a0","structure":"3c26b843ff9f7ff4853ccc734e11b68f71e44603f3c317ef499f9ba0ee785fa4","Why":"396155a2dc8a4bc6cebd8682c9fcdf2c86526876a166c38215acc3ad2915bf9c","What":"2a2e6318889bc27d48b623a36ee9af169097e04a3c23f74c546ddeb26ffccd15","Risk":"833134598ec717afe8e8c9a1330863ccaca2a498cfa290cce5fd4f2693b39ed4","Plan":"710b8349c64fbb41b72fc33f34ebad6aace02b87e239552694786266d3ef1795","Design":"0ed99a3d4057071ef8444af39e22e7450a73013af740eb89be5fd170f75f0311","Acceptance":"d3744526788c452bf79388085242567a2174218092e6eb7110bc4ab17f5f278d","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"df2185ce35c9ddf14c915a6f9e8ce391f18078a2d5299ba14c1f7a159a406ad7"}
---
# One review verdict semantics and one comparison scope

## Why

A reviewer can keep a blocker open, yet the code that reads history does not check whether a pass left blockers behind. A later round can also cite a line from the original change that did not change this round. Whether that finding blocks must not depend on which command is reading it.

## What

Give live code review and offline replay one rule for applying a verdict. Give every caller one place to ask which commits, paths and lines count for its question. Keep valid sealed records, review packets, Git evidence and CI selection compatible. Refuse inconsistent verdicts rather than guessing or silently dropping entries.

## Risk

Users: Implementers, reviewers and owners of stories and quick changes, maintainers reopening older stores offline, and CI jobs selecting tests on direct and merge checkouts.
Threats: A malformed report hides a blocker, a valid pass becomes unreadable, a line number refers to the wrong snapshot, or a narrower tree lets unreviewed code through or hides a regression. Trust local Git and existing seals as consistency checks, not proof of identity or protection against a writer who can replace history.
Scale: One item and its ordered rounds per replay, several roles per round, hundreds of items per store and thousands of tracked paths per checkout. A lock may cover 128 files; a merge may have more than two parents.
Good enough: Every existing verdict replays to the same state at every round without Git. No pass with blockers, empty request, ambiguous citation or incomplete comparison succeeds. A compatibility difference stops rollout. No additional repository scans per finding, role or locked path.

## Plan

First capture the current replay results and comparison decisions. Use them to distinguish intentional refusals from regressions. Centralize scope selection before feeding its citation facts into the shared verdict rule. Compare old and new results before switching readers and writers together. Require independent plan review and owner acceptance before breakdown or implementation; lock failing behavior tests before changing production code.

## Design

### [triage] Where a wrong decision travels

components: yes | lib/src/checks.dart:882 | Live checks and replay serve the CLI, graph and CI.
state: yes | lib/src/code_review.dart:2512 | A verdict advances rounds, blockers and pass evidence used by later transitions.
concurrency: yes | lib/src/code_review.dart:3132 | HEAD can move while finish reads ancestry and trees.
boundary: yes | lib/src/configuration.dart:23 | Git supplies objects; stored reports must remain usable without them.
volume: yes | lib/src/test_lock.dart:1008 | Repeated parent scans per locked path would multiply work on large merges.
harm: yes | tool/ci_suites.dart:95 | Wrong provenance can suppress a runnable test.

### [context] Two differences that matter

At ad90e01, `lib/src/review.dart:93` already decides whether a finding blocks. In `lib/src/code_review.dart:2065–2400` the writer counts blockers and emits advice. At 2471–2577 replay separately removes closed IDs and adds findings. It skips malformed entries, substitutes round one for missing or non-boolean scope and records a pass without checking the result. Live submission derives a round base from the last reviewed candidate (1057); packet and verdict read the stored base (1582, 1944). These are different sources of the same decision.

The repository has nine stories with eleven code verdicts: ten passes and one request. All ten stored findings have boolean scope. `s-6fb94ca2` goes from request to resolution; `s-2cd6930a` has two passes. Real history alone does not exercise a false scope bit or a retained blocker.

### [decisions] Preserve facts, not two algorithms

Keep the wire and sealed formats distinct. The live client repeats submission identity on each role and cannot set IDs, scope, skill or selection reason. The stored report has one envelope, enriched roles and normalized findings. Do not feed one shape to the other's parser. Normalize each into the same typed facts, then run one pure `applyCodeReviewVerdict` function. Do not add a replay flag to relax the rule. Keep plan review and its shared finding vocabulary unchanged.

Require explicit boolean scope on stored findings. Neither round number nor a current checkout can recover missing evidence. Missing, null and wrong-type values are invalid, not false. No known baseline finding needs an exception. If a valid historical producer contradicts that assumption, stop under the compatibility rule below rather than silently changing its result.

### [modules] Two questions, two interfaces

Keep verdict application in the code-review module. `prepareCodeReviewVerdictAsync` and `replayCodeReviewVerdict` supply prior state, pinned submission and roster, workflow verdict role and release destination, event context and decoded role reports. Return either a diagnostic with field location or a proposed update: ordered blockers by role, normalized reports, advice entries and round/pass changes. Keep indexing, decision coverage and classification private. Live preparation consumes the result for evidence and section edits, never mutating the snapshot. Replay installs the update only after all checks succeed. Exercise this interface through live verdicts, replayed state and the next reviewer packet.

Add one internal `lib/src/comparison_scope.dart` module above `ComparisonSource`. Expose named operations for submission, pinned packet, verdict citations, exact checkout, finish evidence, lock provenance and CI inventories. Callers give the question and its evidence, not booleans for ancestry, exclusions or old-side handling. Return only the requested comparison, citation lookup, proof facts or indexed inventory, or the existing operation-specific failure. Move shared diff and digest machinery with the policy as needed to avoid a dependency back on review orchestration. Keep filters, fallback, parent selection and lookup sets private. Test with the existing in-memory and Git adapters; no new transport, workflow switch or public plugin contract.

### [interactions] From report to recorded result

Live preparation keeps strict JSON, current revision, envelope and per-role identity checks, checkout verification and citation lookup. Replay checks stored structure and matches item, submit position, candidate and round to the active submission. Validate revision shape but do not compare a past revision to today's file. Check stored skill and reason against the selected role, not installed resources. Validate finding core, canonical ID, citation shape and scope without rereading Git. Offline replay can check internal consistency, not recompute line membership. Reject malformed nested entries with a history field diagnostic, never a cast failure or partial success.

Require exactly one report per selected role, no excluded actor and a participating lead. Preserve existing actor-pair rules, including a participant covering multiple roles. Generate live IDs as round.role.one-based-index within the role. Preserve input order for live advice, escape it once and store reports in roster order. Replay never appends advice to Notes. Keep lock checks and proof replay in their existing phases: a passing verdict needs the candidate proof with pending removed where configured. No evidence, advice or state change survives a refusal.

### [state] Apply one round atomically

Index the prior open findings by role and ID. Require one decision with a nonblank reason for each, rejecting missing, duplicate, foreign, closed and newly issued IDs. Keep `open` in prior order, remove `resolved` and `advice`, and emit advice for the latter. Append new blockers in finding order; emit other findings as advice. Use `isBlockingReviewFinding` once per new finding: only blocking classes qualify, critical anywhere and major only in changed scope. Count the resulting open set across all roles. Pass requires zero; request requires at least one. Keep the existing `code_review.open_blockers` and `code_review.no_blockers` refusals.

On success advance completed rounds and last reviewed candidate. Pass records event position, candidate and the submission's candidate tree digest. Request preserves the existing batch increment unless the event goes to the pinned release status; retain the zero-to-first-batch convention. Preserve routing, handoff, withdrawal, reassignment, revision and prior pass invalidation rules outside this fold. Use workflow roles and pinned state, not command names or today's thresholds.

### [review-scope] What the reviewer saw

Submission fixes the first supplied base across resubmissions. Require candidate HEAD before and after the cumulative comparison and base ancestry. Use that base to candidate for signals, size, rank and cumulative manifest. Keep verified lock exclusions limited to the configured size count. Round base is the last candidate with a verdict, not the last attempted submission, otherwise the fixed base. Pin both bases and diff digests; reuse equal comparisons. Do not add an ancestry requirement between successive candidates.

Packet and verdict use the sealed round base, falling back to the sealed cumulative base when absent. Roster-only reads need no diff. A role packet reconstructs only the round diff without a HEAD check and checks the round digest (legacy fallback: cumulative digest when present). Never substitute the checkout for a missing object. Verdict first requires HEAD equal to the candidate or an identical reviewed tree, not ancestry. Code acceptance still requires the exact candidate HEAD.

Verdict lookup returns invalid, valid outside the round, or valid in the round. Round one uses cumulative changes for both validity and scope. Later rounds allow old content only from the round diff and new content from either diff, keyed by exact path, side and line. A cumulative-only new line is valid but outside scope. An old line with the same number in both diffs refers to the round base. EOF metadata requires new side, line 1 and an EOF change in either diff. Only round membership sets the bit, including for metadata. Opaque changes do not invent lines. Preserve packet contents even though the verdict can accept cumulative-only new citations.

For review diffs and tree equality exclude exactly `.dandori/plans/` descendants and `.dandori/.lock`. Keep workflow files visible. Preserve sorted path, mode and object identity, separate change-manifest and candidate-tree digests, exact line/EOF handling, opaque changes and existing diff limits.

### [evidence] Finish, locks and CI ask different questions

Finish brackets ancestry and tree checks with stable HEAD reads. Current HEAD must descend from or equal the latest passed candidate and match its reviewed tree. Direct tested commits must independently do the same. For PR evidence apply that rule to PR head; tested merge must differ from head and candidate, have at least two parents with PR head second, and match the reviewed tree. Preserve ordered ancestry proof fields and separate candidate and tested lock proofs. No substitution of first parent, merge base or branch tip.

`lib/src/test_lock.dart:992–1025` reads **all distinct parents**, not only the first. Keep that union for lock and upgrade at the original lock commit. A root has an empty baseline. Skip unnecessary reads for empty manifests. A case-folded match, directory at the path or file at an ancestor in any parent means pre-existing. Missing parent evidence is an error, not absence. Keep the lock's exact HEAD checks and use complete pinned trees for verification, corrections and source evidence, never review exclusions. Lock policy still owns grants, digests and retirement.

`tool/test_target.dart:239` compares the working store to the explicit CI checkout's `.dandori/` inventory except `.lock`, including plans, before workflow loading. Preserve regular-file, link, membership and byte checks. `tool/ci_suites.dart:95` needs the complete checkout inventory for discovered suites and lock evidence. Keep exact expected SHA checks around selection, including detached merges, and no launch on failure. Do not infer checkout from event head or require parent history for CI inventory. Leave discovery, task-state skip rules, batching and workflow composition with their callers.

### [limits] Keep reads bounded and changes separate

Index blockers and citations once per application and scan each distinct parent once per baseline. Reuse identical comparisons within a question; never cache live HEAD across fences. Preserve existing error distinctions and read order, including unreadable versus negative ancestry. Keep Git outside the store lock. The parallel guarded-commit plan owns `engine.dart`, `store.dart`, revalidation and persistence. Preserve the existing prepare/replay interfaces and store constants; coordinate if either contract moves. No setup, skill pins or Git adapter changes.

Keep `code_review.tree_changed` and finish checkout mismatch on a shared branch. Candidate isolation, per-story branches and parallel scheduling belong to the parallel-stories plan. No packet redesign, new reviewer independence policy or change to CI eligibility.

### [verification] Prove compatibility before cutover

Before refactoring, capture a frozen, self-contained corpus under the test tree from ad90e01 covering all nine existing reviewed stories and their eleven verdicts. Preserve exact sealed event data, required workflow versions and replay context. Record baseline results with the old reader, independently inspect them and freeze expected values. Check full sealed records and observe every verdict prefix through the replay interface, not by truncating and resealing Markdown. Compare diagnostics, status, ordered blocker fields and IDs, completed and batch rounds, last candidate, pass position/candidate/digest, proof acceptance and next eligible action where applicable. Include intervening resubmissions. Never have a test open the live store or repository prose. Separately run a read-only old/new comparison on the current store before rollout to cover records added since capture.

Any changed result on an existing valid record blocks cutover. Report item, event, old and new results and stop for review. Fix the regression or obtain an explicit owner decision on a separately reviewed compatibility or migration proposal. Never rewrite a seal, drop a record, refresh expectations to hide a difference or retain a second permissive fold.

Use in-memory multi-round fixtures for malformed events and scope combinations absent from history. Compare live accepted evidence after encode/decode with the proposed state. Use recording sources to assert requested commits, order and work counts, plus small real Git fixtures for merge and checkout behavior. Keep planner-locked new cases in sibling suites. Use one injected clock per test, explicit environments and absolute child working directories, one temporary directory per integration test and await exit and handle closure before cleanup. No sleeps, timing assertions or retries. Run focused mise targets locally and full Windows, macOS and Linux suites only in CI.

## Acceptance

- All eleven baseline verdicts replay offline with identical intermediate and final results; the current-store comparison reports no unexplained differences. A changed valid result blocks release.
- Both live and replay paths reject a pass retaining any blocker and a request with none. Multi-role rounds preserve IDs, advice order, decisions, batch routing and pass evidence through reload for stories and changes.
- Invalid role, finding, scope, decision, identity or required proof fails with a located diagnostic and no partial update. A missing scope bit never derives authority from a round number.
- Submit, packet and verdict agree on pinned comparisons after withdrawal and resubmission. Tests distinguish cumulative-only new, round-only old, coincident line numbers, EOF, opaque changes and missing objects. Digests, signals, reviewer selection and packet output stay compatible.
- A store-only commit can satisfy reviewed-tree equality but not exact HEAD. Workflow edits, wrong ancestry, wrong merge parent, different merge tree and moving HEAD fail at the existing gates.
- A path present only through a second parent, case alias or file/directory collision remains pre-existing. Root and unreadable parent differ. CI checks the exact checkout, detects dirty store records and preserves run, skip and retirement decisions without new history requirements.
- Comparison work does not grow with the number of reports citing the same diff or files sharing a parent baseline. Replay performs no repository reads. No caller independently chooses a fallback base, tree filter or parent set.

## Open questions

None.

## Notes

Baseline: ad90e01, after the Git port. This proposal changes no records other than this plan.
