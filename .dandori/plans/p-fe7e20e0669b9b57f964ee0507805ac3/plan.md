---
format: 3
id: "p-fe7e20e0669b9b57f964ee0507805ac3"
kind: "plan"
status: "review"
summary: "Give Markdown records readable names, migrate old stores without changing their bytes, generate a root index and show a list table without changing JSON."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T12:50:53Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T12:51:00Z"}
seal: {"metadata":"a7543bfc8912a56ed485fcb6abfee77e6b2fb634e23b9e0fb7028ddeca00a313","structure":"7ca7b42a58ce888b44e8aac7d6034b9c463b8b54bfe3bce9e7ec087ebb9f54b1","Why":"c5fb6caec08d85e1cf199942c4e19bd2385517684a508e6430e3866da4221b13","What":"d6d3acdb87dba085fd7f88584fbb19ac28a630a72b457b83940ca3ecd27cc027","Risk":"d784b04c5b645cac6714cc4057990f47b646b53ab6f725f6315fae794f94c2d9","Plan":"55467bbf0a997a01e61a8c5e3f1bc8cdf32b6eccb5d8d3a03a8e1bf1a4005104","Design":"810f515de87fda12f28be08a2ad9bbd3a9ee67162e725458d1b994cedaa1817c","Acceptance":"e8413fd6cfc6a9c7fc0a4f15e834344949bd17548349bbd6d3088d744bb9ed83","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"d6e2229720a60c8f29421e9e62f88272fd2a952d27b208be0513f704a66c1341"}
---
# Readable store paths, index and list

## Why

Opening `.dandori/plans/` shows twelve IDs. Every root file is called `plan.md`, even for a quick change. A person looking for the guarded commit design has to open files or leave the browser. A script already has a better handle than a title: the full ID in each record. Keep it.

## What

Give new records readable names, move existing records without changing their bytes, and let people browse one generated Markdown index or scan a table in `dandori list`. Keep ID lookup and the current `list --json` protocol. Migrate this repository as part of delivery.

Keep tasks as records. No new planning level, story gate, requirement IDs, review policy, round settings, remote migration, Git hooks or automatic Git operations. Do not edit the parallel review settings.

## Risk

Users: Owners with their only local copy, agents sharing a checkout, people browsing Git, maintainers of custom workflows and scripts on Windows, macOS and Linux.
Threats: A partial move can hide a child, replace another file or make a release appear incomplete. A link can redirect a write. A merge can duplicate an ID or leave an index pointing at yesterday's paths. A title can include control characters or Markdown. Changing a sealed byte can invalidate old approvals and test evidence.
Scale: At 93b0a02 there are 9 plans, 3 changes, 10 epics, 37 stories and 108 tasks. Include every later arrival, including this plan. Expect hundreds of records per checkout, long absolute Windows paths and writers that share the project lock.
Good enough: High risk. Never overwrite another record or user file, lose or invent an ID, follow a link, rewrite record bytes, reseal history, change test locks or report a partial migration as complete. Every interrupted rename sequence must reopen and resume. Never trust the index for a decision. Refuse ambiguous stores before mutation. The lock excludes cooperating writers, not hostile editors, simultaneous Git operations or disk loss. Require exclusive use during upgrade and a recoverable checkout or backup.

## Plan

Review the design independently. After owner acceptance, break down and lock failing tests before implementation. Ship both readers before moving anything. Add the table and index, exercise recovery, then migrate this checkout with the new CLI in a separate rename commit. Coordinate the cutover with other branches so nobody runs an older writer against renamed records.

Estimate: 14 tasks in four groups. Allow four for path discovery and writing, three for the index, two for list and five for migration, compatibility and rollout. Two new capabilities (index and migration), two changed (Markdown storage and list), no separate spec files. Estimate 65 KB handwritten code and guides, 55 KB tests, no generated code, 5 KB generated index, 80 KB planning records and 40 KB rename metadata. About 245 KB total and 85,000 review tokens including context. Review exact renames by path and blob equality with rename detection, not as deletion and reinsertion of 1.77 MB of historical data. If a review cannot preserve that distinction or scope grows past budget, stop for a split decision before proceeding.

## Design

### [triage] Where names matter

components: yes | lib/src/store.dart:367 | Discovery, guarded writes, check and Git consumers must agree on which file owns an ID.
state: yes | lib/src/store.dart:946 | A directory can move before its contents have their final names.
concurrency: yes | lib/src/guarded_commit.dart:997 | Repair can publish children even if the requested command later fails.
boundary: yes | lib/src/discovery.dart:286 | People need columns while scripts depend on the exact JSON stream.
volume: yes | tool/test_target.dart:184 | A migration changes every tracked record path in one checkout.
harm: yes | lib/src/store.dart:1019 | A replacing rename at an occupied destination can destroy the only copy.

### [context] What is authoritative

MarkdownStore currently expects `.dandori/plans/<full-root-id>/plan.md` and `<workflow-directory>/<full-child-id>.md` beneath that folder. Children are flat by kind, even when their logical parents are nested. The loader infers expected IDs before decoding. Replacement uses pathsById, but creation reconstructs the root path. The guarded commit can publish a root and children in stages and repair a pending release before another decision. The list renderer already receives filtered graph rows. None of these operations needs a persistent lookup database.

### [decisions] Freeze names, not titles

Keep `plans` and the effective workflow's child directory names. Give the root directory and its Markdown file the same stem, for example `plans/one-guarded-commit-p-a4006ff9/one-guarded-commit-p-a4006ff9.md`. A task goes under that directory as `tasks/check-the-lock-t-12345678.md`. No extra parent directories. The short ID is the workflow prefix, a hyphen and the first eight lowercase hex digits. It is a hint, not a reference.

At creation or first migration, lowercase ASCII A-Z, keep ASCII letters and digits, replace each other run with one hyphen, trim edge hyphens, take the first 32 ASCII characters and trim a trailing hyphen. Use `item` if empty. No locale, transliteration, raw separators, device basenames or trailing dots. Persist the choice in the name alone. Later title edits update displays but never move a file. Validate the stem grammar and the prefix against the decoded ID, not against today's title.

Reserve existing stems first. Allocate in full-ID order within each destination directory. On an equal stem under case-insensitive comparison, extend the hex part one digit at a time through 32. Never shorten an existing name when a peer disappears. Refuse unrelated occupants, duplicates and case aliases, not just exact matches. Different slugs can share a short suffix. Only globally unambiguous ID prefixes work at the CLI. Never use a slug for lookup.

Cap each component at 255 UTF-8 bytes and 255 UTF-16 code units. For Windows require each absolute file path including temporary names to fit 259 UTF-16 units and each directory to fit 247, excluding NUL. Count separators and the canonical checkout prefix. Preflight intermediate and final paths, workflow directory names and the index. Do not vary committed names with checkout depth. Report the offending path and required shortening before publication, advise a shorter checkout and allow retry. Apply native filesystem limits elsewhere. Do not truncate IDs or opt the machine into long paths.

### [modules] One owner for each decision

Put stem allocation, parsing and move planning in a private store layout module. Give it workflow kinds, decoded identities, titles, occupied paths and path budgets. Return a deterministic placement or ordered move set and diagnostics. Keep filesystem checks and renames inside MarkdownStore. Its locked snapshot maps full IDs to actual paths and root directories. Decode the sole root first, then children. Check folder, filename, kind, workflow directory and logical root membership. Preserve duplicate, misplaced, malformed, missing and changed-record diagnostics. Never drop an invalid row silently or make a second copy win. Sort logical results by existing graph rules, not disk name.

Keep the public Store and Snapshot record contracts. Give the guard a narrow optional Markdown maintenance capability scoped to the locked writable snapshot. The engine parses `migrate-store [--dry-run] [--json]` and `reindex [--dry-run] [--json]`, with normal root and workflow selection, delegated person and agent identification, help and command collision checks. Only the guard invokes maintenance writes. Reject unsupported backends explicitly. No paths supplied by callers, no record transition or new approval. In-memory stores keep ordinary operations without a disk index.

A pure index renderer takes the validated graph and actual locations and returns canonical bytes. The store owns comparison and atomic publication. The check command requests freshness separately, never as graph validity. Keep the table in discovery.dart after filterTreeItems. Tests cross these boundaries through store snapshots, real commands and the existing Git and guard interfaces. Inject failures at filesystem operation boundaries, not in command output.

### [interactions] The same guard protects movement

Use a maintenance decision in guarded_commit.dart, not a CLI loop around file APIs. Acquire the same exclusive project lock, load the effective configuration and complete snapshot, validate layout, seals, graph, membership and pending releases, then plan all moves and index publication. Do not run automatic release repair, external actions, imports or prompts in maintenance. Refuse migration on pending releases or unimported edits. Point to ordinary guarded repair or restoration first. Reindex may describe the actual records of a valid pending release, never fabricate missing children. Refuse unresolved record conflicts.

Revalidate configuration and source inventory under the lock immediately before the first mutation. Include actual paths and raw byte digests, not only normalized revisions. Check containment, types, destination vacancy and source identity at each step. No links, junctions, traversal, special entries, unknown contents riding in a moved folder or cross-volume copy fallback. Use same-parent atomic renames with no replacement under the exclusive-writer contract. Stop on changed inputs, occupancy, lost acknowledgement or I/O error. Report the operation and last confirmed progress, never guess whether to undo it. Reload before continuing. Use existing validation, usage and storage exit classes. Keep the lock through final verification and index publication.

Ordinary guarded creates, including generated children and release repair, allocate readable names under the actual root directory. Reserve the complete known batch and check path budgets before publishing its first record. Replace in place, including legacy files. After staged work reacquire and derive physical placement from the fresh view. Never publish to a remembered pre-move path. Preserve the existing release receipt and repair rules.

### [state] Resume from the files

Process roots by full ID. First rename the legacy root directory as a unit. Next rename `plan.md` to the chosen directory stem plus `.md`. Then rename remaining legacy children by full ID inside each kind directory in directory-name order. A readable folder with `plan.md` is an intermediate state. Accept legacy or readable children under either folder style, including after merges. A readable root file must match its readable folder. Require exactly one root and one physical record per full ID. Reject both copies even when identical. No journal, forwarding files or second authoritative tree.

Dry run and apply use the same planner. Show each directory operation and every record's original and final project-relative path with full ID, including inherited directory changes. JSON carries ordered operations, record mappings, index action and diagnostics. A preview never initializes a store, sweeps stale temps, repairs, moves or writes an index. Only normal lock bookkeeping is allowed. Suppress the loader's stale-temp sweep during maintenance. Refuse unexpected leftovers with cleanup guidance rather than moving them. A missing store stays missing.

Rerun the same command after interruption. Already readable names reserve their slots. Recompute remaining work from a fresh validated snapshot. A moved folder fixes its root file name even if the title changed. Reopen after moves and compare full ID sets, raw bytes by digest, revisions, parentage and final paths against the starting inventory. Only then publish the index. Failure after the last rename needs only a fresh verification and index repair. Another run on a current store reports zero moves and writes nothing. No promise of rollback across files.

### [history] Old evidence stays at its original revision

Resolve live record references by full ID through the snapshot. For a legacy record address in a current-store lookup, parse only the exact old relative grammar, validate full root and child IDs, kind directory and ancestry, then use the current mapping. Do not search by basename, resolve arbitrary paths or rewrite stored strings. Historical Git reads still use the recorded commit and exact tree path. Keep Git citations, test paths, comparison scope, release receipts and lock proofs literal. Do not redirect a missing historical blob to today's file. Replay uses the original record content and IDs. Old links in prose remain historical text, not live filesystem aliases.

Keep tool/test_target.dart's checkout-to-tree comparison strict for both layouts and the tracked index. Do not ignore a dirty store to make CI pass. Verify the migration commit with identical Git blob IDs and modes for each moved record. Separate lifecycle writes from the move commit. Before merging another branch resolve duplicate old and new copies by ID using Git history and valid CLI operations. Never pick the newest file automatically. Re-run migration for legacy arrivals.

### [index] A disposable view for people

Track `.dandori/INDEX.md` outside `plans`. Start with a fixed generated-file marker and the regeneration command. Emit UTF-8 without BOM, LF and one final newline. One row per root, including closed work, in full-ID order. Link its current title to the relative root file, show full ID, kind, status, owner, UTC creation date from the first history event and counts of all descendant stories and tasks including closed ones. Show zero for no matches and `-` for an absent optional value. Count by the effective workflow's kind identities, no inference from filenames. Encode link segments, escape Markdown and HTML and flatten controls so a title or owner cannot add rows, links or markup. No wall clock, absolute path or Git metadata.

After every guarded record-writing lock interval, including repair, import and multi-child release, refresh once from the actual resulting snapshot before unlock. Cover first initialization and known partial writes even when a later decision refuses. Never present an uncertain or invalid snapshot as current. On uncertain publication require a reread. Write only changed bytes via a flushed same-directory temporary file and atomic replacement. Refuse unsafe targets and unmarked user files before writing. If index publication fails after a record commits, return a nonzero storage diagnostic identifying the committed work and directing the caller to reindex, not to repeat the transition. Preserve any original failure. No rollback or extra history event.

On nonempty Markdown stores `check` reports `store.index_stale` and exits 1 for missing, edited, conflicted or outdated content, including legacy checkouts. Compare against freshly rendered bytes, not timestamps. Distinguish unsafe paths and I/O errors. Do not generate on check or let stale bytes block list, show, replay or repair. No index required before the first record. After every merge resolve records first, run `dandori reindex` even on a clean textual merge, stage the result and run `check`. For an index conflict discard both versions using the same command, never hand-merge rows. Recognize generated conflicts by the common marker or markers on both sides. If ownership is unclear, stop and have the person preserve the file elsewhere before regeneration. Document the post-merge command and require the freshness check in checkout validation. No background watcher.

### [table] Preserve the machine interface

Plain list prints a header and one line per selected item. Left-align full ID, kind and status to the widest selected value or header, with two spaces between columns. Put the complete title last. Render controls visibly without terminal escapes or extra rows. Keep existing invalid markers, stderr diagnostics, release-pending footer and exit codes. Empty selection prints the header only. No color, terminal-width dependency or truncation. Preserve tree order and every filter. Leave JSON construction untouched, including key order, whitespace, final newline, warnings, failures and pending releases. Never add index state or paths to those rows.

### [limits] Roll out without weakening old checks

Use one inventory and indexed parent lookups per view, one descendant count pass and one final verification scan. Stream file digests. Keep metadata proportional to record count and path length. Do not reopen the whole store per move. Bound collision probes by the remaining ID digits. Use work counts, not time thresholds.

Update shipped help and user guides for the layout, backup, preview, interruption, merge and table. Existing native fixtures in test/support/native.dart and test/publishing_cycle_test.dart construct old paths. Preserve deliberate legacy seeds. Locate newly created files independently by decoded full ID and assert their placement. Keep old Git fixtures literal. Inventory affected tests before changing them. If a protected assertion or helper needs correction, stop for planner review and the required owner grant. Never change a lock as part of migration or weaken an assertion to pass. Format new tests before locking.

### [verification] Prove every interruption boundary

Use self-contained fixtures and shipped code only. Capture exact pre-change JSON bytes on deterministic fixtures. Exercise renamed workflow kinds, custom directories, both root kinds, nested ancestry, title edits, ambiguity, collisions, empty slugs, Unicode, reserved names, escaping and Windows boundary paths including temp names. Use real temporary directories for native moves and Git checks. Close handles before cleanup. Synchronize competing writers by events. Inject interruption before and after each rename, after index replacement and on acknowledgement loss. Reopen each prefix with a new session. Compare raw bytes, logical results, locks and replay outcomes. Cover unsafe occupants, concurrent configuration changes, stale indexes, clean and conflicted merges, partial release and repair. Assert codes, paths, byte streams and event order, not diagnostic prose or elapsed time.

Run targeted files locally and the full Windows, macOS and Linux matrix only on CI. Separately, the release operator previews the real checkout, compares the inventory and Git blobs before and after, checks the store, reruns the preview and records the result for review. Never read project plans as test fixtures.

## Acceptance

- Fresh plan, quick change and descendant paths follow the naming rules. Title changes stay in place. Old, mixed and migrated checkouts resolve the same full IDs and unique prefixes. Ambiguous IDs, duplicates, misplaced records and unsafe paths cannot select or overwrite a record.
- Preview enumerates every move without changing content. Apply moves all 12 baseline roots and 155 children plus later records. Every interrupted prefix reopens and resumes. A second apply makes no changes. Overlong Windows paths and preflight conflicts leave all sources intact.
- The guard prevents stale publication. Migration does not repair releases, modify history, change locks or alter any record byte, revision, digest or Git mode. Historical evidence replays at the original commit. A current legacy address reaches only its verified ID.
- The tracked index points to every root with accurate fields and counts after writes, repair, migration and post-merge regeneration. Check detects missing, stale and conflicted output without writing. Reindex repairs it without replaying a transition or overwriting unrelated files.
- Plain list aligns filtered rows and preserves diagnostics. Identical fixtures produce byte-identical JSON on success, empty results, pending releases and errors. The index never participates in identity or selection.

## Open questions

None.

## Notes

Owner item 602, rollout plan 2. Keep the parallel review-round change independent. Reconcile any records added on main before the final migration and index check.
