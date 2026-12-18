---
format: 1
id: "p-65ad816e95fc4c97b4ab0269df528f39"
kind: "plan"
status: "review"
summary: "Define how dandori stores a plan and its work, then build a local CLI that checks documents and returns the parts an agent needs."
parent: null
depends: []
design: []
history: [{"action":"create","to":"review","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:44:01Z"},{"action":"withdraw","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z"},{"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z","section":"What"},{"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z","section":"Design"},{"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z","section":"Acceptance"},{"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z"}]
seal: "430d68fd87c46fd0a448d6585c3cfb4f5d2040928477cecef163959927f4113b"
---
# The plan format and the first local CLI

## Why

A reviewer needs to see what the author proposed and how the author intends to build it. An agent working on one task needs much less. If both read separate copies of the design, a correction can reach the reviewer and miss the agent.

Keep one plan. Give each part of its design a stable name so the CLI can return the relevant text with a task. Make the CLI check the links and the review record before anyone relies on a status label.

## What

Define version 1 for plans, epics, stories and tasks. Try it first with this hand-written plan. A reviewer can request changes or report a pass. Only the owner can then accept this plan. Break it down after that decision.

Build a Dart library and a local Markdown CLI. The CLI should check all four kinds and show an item or part of its design. Authors can create a draft plan, replace a section, import a correction and submit or withdraw the plan for review. That is enough to write the next proposal through the CLI and try a task handoff on sample data.

Include the development setup in the first implementation. Pin Dart with mise, install the selected Dart skills locally and keep full test runs on CI. People using the compiled CLI need none of these development tools.

Do not ship an approval command until a person can approve under an identity the agent cannot use. The first CLI checks the shape and consistency of approval records, not their authenticity. It cannot authorize execution. It does not create child items, run work, amend or archive plans, assign people, sync trackers or install integrations.

## Plan

Start with a small example of each kind in test fixtures. Parse each document in isolation, then check links and status across a plan. Use the same results for a complete read and a task handoff. Add draft writes last so every write goes through the checks a reader uses.

For this first change, record review and the owner's decision in the review conversation before any breakdown. Until the CLI exists, the author transcribes only decisions that actually occurred. Keep the original review and decision as evidence. Do not treat a transcription as proof of identity.

After the first working CLI, compare the hand-written plan with one written through the CLI. Check how much unrelated text reaches a task and how often edits force another review. Revisit the format before adding verified reviews and approvals, then child creation and a first executor that can select and finish one ready task. Design team approval rules before implementing approvals.

## Design

### [records] Fields shared by all stores

A store returns a record with the fields below, a title and an ordered set of Markdown sections. The section names depend on the kind. The title is a nonblank single line. All fields are required unless a rule says otherwise. Strings use Unicode. Reject unknown fields, wrong types and duplicate keys at every level.

| Field | Type and allowed values |
| --- | --- |
| `format` | Integer `1`. Refuse other versions without rewriting them. |
| `id` | Immutable string. Use `p-`, `e-`, `s-` or `t-` for plan, epic, story or task, followed by 32 lowercase hexadecimal digits. Generate 16 random bytes with a secure source and check uniqueness across the store, including archives. |
| `kind` | One of `plan`, `epic`, `story`, `task`. It must match the prefix. |
| `status` | String from the transition rules below. It must equal the last event's `to`. |
| `summary` | Nonblank single line of at most 240 Unicode scalar values. Include it in a child's context instead of copying the parent's body. |
| `parent` | `null` for a plan. Otherwise the ID of the immediate parent. |
| `depends` | Ordered list of distinct task IDs. Empty except on tasks. |
| `design` | Ordered list of distinct design references. Empty on plans and epics. A story or task can use an empty list if no part applies. |
| `history` | Nonempty ordered list of events. Append one per write. Never sort by time. |
| `locks` | Map of section names to digests. Required on `passed`, `accepted` and `done` plans and on plans dropped directly from `passed` or `accepted`. Absent otherwise. |

A store also returns an opaque revision for a conditional write. The Markdown store uses `seal` for this purpose. A tracker can use its own version and keep the extra fields in metadata. Never use a tracker number, a title or a path as the dandori ID.

A plan owns epics, an epic owns stories and a story owns tasks. Require each level for this trial. Skipping levels would give a task several possible parent kinds and change how it inherits design references. Create children only after acceptance. A done or dropped plan retains its children and must have an acceptance event if it has children. Find children by `parent`, never by a second list in the parent.

Only tasks in the same plan can depend on one another. Reject missing targets, self-links and cycles. A dependency must be done before work starts. A dropped dependency does not count as done. Refuse to drop a task while a live task depends on it. Here a live item is one that is neither done nor dropped.

### [markdown] Markdown encoding and addresses

Use UTF-8 without a byte order mark. Accept LF or CRLF and normalize to LF before parsing or hashing. Reject bare carriage returns and NUL. Require a final newline. The first line and the closing line of front matter are exactly `---`. Between them write one `key: value` per line in table order, then `seal` last. Encode each value as single-line JSON with unique keys. This subset of YAML keeps dates and IDs as strings and avoids implicit type conversions. `seal` is a quoted digest.

The next line is `# ` and the title. After that use the following exact `## ` headings once each, in order. Separate the title, headings and bodies with blank lines. Every body must contain non-whitespace text. Use `None.` when there are no notes or open questions.

| Kind | Headings in order |
| --- | --- |
| Plan | `Why`, `What`, `Plan`, `Design`, `Acceptance`, `Open questions`, `Notes` |
| Epic | `Outcome`, `Acceptance`, `Notes` |
| Story | `Scenario`, `Acceptance`, `Notes` |
| Task | `Work`, `Acceptance`, `Notes` |

Parse lines, not rendered HTML. Outside fenced code, reserve lines starting in column one with one to three `#` characters followed by a space or end of line. Reject any such heading outside its defined position. Deeper headings, indented lines and Setext underlines have no structural meaning. A fence starts in column one with at least three backticks or tildes and optional info text. It ends on the same character repeated at least as many times with only trailing spaces. Ignore headings inside it. Reject an unclosed fence.

Design consists of one or more blocks headed `### [key] Title` with a nonblank single-line title and a nonblank body. No preamble. A key matches `^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$` and is unique within the plan. Keep it when the title changes. A reference is the owning plan ID, `#` and the key. For example, `p-65ad816e95fc4c97b4ab0269df528f39#records` selects the field definitions. Reject references to another plan or a missing key. Only typed fields create links. Prose examples never do.

Acceptance has one or more lines starting with `- ` and nonblank text, one criterion per line. Open questions has either `None.` alone or one question per line starting with `- [blocking] ` or `- [nonblocking] ` and nonblank text. Ignore blank separators in both lists. A reviewer judges the answers and the criteria. The parser checks their shape. To resolve a question, revise the affected section and remove the question before resubmitting.

### [states] Who can change status

An author is a person or their agent. A reviewer is a person or agent assigned to review, distinct from the author acting on that revision. The owner is a person. The CLI checks the current state and prerequisites before writing. There is no general status override. The tables list every transition, including ones reserved for later commands.

| Plan action | Before | After | Who and condition |
| --- | --- | --- | --- |
| `create` | Absent | `draft` | Author. Only during the hand-written bootstrap may an author start at `review`. |
| `submit` | `draft` | `review` | Author, after structural checks. Blocking questions are allowed here. |
| `withdraw` | `review` | `draft` | Author, to revise the proposal. |
| `request` | `review` | `draft` | Reviewer, with reasons. |
| `pass` | `review` | `passed` | Reviewer, after all checks pass and no blocking questions remain. Record the review and lock the reviewed text. |
| `revise` | `passed` | `draft` | Author. Discard current locks and require a fresh pass. |
| `accept` | `passed` | `accepted` | Owner, on the same reviewed revision with matching locks. Record which pass authorized it. |
| `finish` | `accepted` | `done` | Owner, after the child check below. |
| `drop` | `draft`, `review`, `passed` or `accepted` | `dropped` | Owner, with a reason and no live children. Retain any locks. |

| Work action | Before | After | Who and condition |
| --- | --- | --- | --- |
| `create` | Absent | `open` | Author under a live parent in an accepted plan. |
| `start` | `open` | `active` | Assigned person or their agent, on a task with all dependencies done. |
| `block` | `open` or `active` | `blocked` | Assigned person or their agent, with a reason. |
| `resume` | `blocked` | Previous `open` or `active` | Assigned person or their agent, once the reason clears. Read the prior state from history. |
| `finish` | `active` for tasks, `open` for stories and epics | `done` | Assigned person or their agent, with evidence for Acceptance and the child check for parents. |
| `drop` | `open`, `active` or `blocked` | `dropped` | Owner, with a reason, no live children and no live dependants. |

For the local trial the owner is the default assignee. Only tasks store `active`. Do not start, resume or finish work under a blocked ancestor. To finish a parent require at least one done child and every other child done or dropped. Do not add children after closure. Show counts by child state at read time. An empty story cannot finish. Closing the last task leaves the story open until someone checks its criteria.

For a future tracker, map draft to backlog, review, passed, accepted and open to unstarted, active and blocked to started, done to completed and dropped to canceled. GitHub Issues can close done or dropped items and leave the rest open. Preserve the exact status separately in both cases. A column move alone cannot record a review or a person's approval.

### [evidence] Review, locks and hand edits

Use each event's one-based position in `history` as its number. Every event has these fields:

| Field | Value |
| --- | --- |
| `action`, `to` | Action name and resulting status as strings. |
| `person` | Responsible person's ID as a nonblank string. |
| `agent` | Agent ID as a nonblank string or `null` when the person acted directly. Owner actions require `null`. |
| `channel` | `cli` or `bootstrap`. Only hand-written records before the CLI exists use `bootstrap`. |
| `at` | Valid UTC timestamp string `YYYY-MM-DDTHH:MM:SSZ`. |

Require a nonblank `reason` string for request, block, drop and work finish. On finish it describes the evidence. A pass requires a nonblank `review` string identifying the review and a `locks` map. Accept requires `pass`, the integer position of the preceding pass. Allow only the fields specified for each action.

Two more actions, `edit` and `import`, keep the same status. An author can edit draft text. A person acting directly can import a valid hand edit to draft text with a nonblank `reason` string. Both events require `section`, the exact heading name changed. Import also requires the prior revision string as `before`.

Replay events starting at creation. Compare the reviewer's pair of person and agent IDs with the author's pair on the latest create, edit, import or submit. Reject self-review, illegal transitions, mismatched locks, missing evidence and inconsistent final states. Check current links and child states against the final records. A snapshot cannot prove what a sibling's status was at an earlier instant. Check those conditions at write time.

History cannot establish who controlled an account. A future approval command must verify the reviewer and the owner's authority outside the editable document. An actor flag, a prompt or a checksum cannot do that.

Use SHA-256, encoded as 64 lowercase hexadecimal digits, over normalized UTF-8. At pass, hash each complete level-two section except Notes, starting at its heading and stopping before the next heading. Include intervening blank lines. Add `title` and `summary` as separate keys hashed over their string values without newline. Use exact heading names for the remaining keys. Store the map on the event and in `locks`. Clear the top-level map on revise. At acceptance recompute every digest and require equality with both maps. Keep checking them after acceptance. No command in this change edits accepted content, including Notes.

This locks more than Why and What. Changing a design or a criterion after review can invalidate the review just as much as changing the goal. Leave Notes outside the decision so a later command can append observations. Defer amendments until they can preserve the previous decision, show a diff and a reason, and require review and human acceptance again.

For `seal`, hash the entire normalized document except the complete `seal` line and its newline. Check it on every command. This detects accidental edits even outside locked sections. It does not protect against a writer who recomputes hashes or rewrites history. Report malformed edits as errors. For a well-formed mismatch, report the ID and refuse to show trusted context or write. Never update a seal on read.

Keep the person's edited copy, restore the last known good file, then pass the changed draft section to the CLI. The import operation compares the saved copy against that good revision and allows exactly one changed body, with all metadata and headings intact. It records the edit instead of silently adopting a status or a lock. If no good revision exists, recover it from version control or create a new draft. The first CLI supports this recovery for draft sections only.

### [store] Files, revisions and writes

Use these paths relative to the project root:

```text
.dandori/plans/<plan-id>/plan.md
.dandori/plans/<plan-id>/epics/<epic-id>.md
.dandori/plans/<plan-id>/stories/<story-id>.md
.dandori/plans/<plan-id>/tasks/<task-id>.md
.dandori/archive/<YYYY-MM-DD>-<plan-id>/
```

A later archive operation moves the whole directory of a done or dropped plan under the UTC date of archival, with the same contents. Never overwrite an archive or reuse an ID. Search both roots by ID and treat archives as read-only. Check the date, directory, kind, filename and parent chain against the records. Reject duplicates across both roots and misplaced files. One file per item avoids a shared counter and keeps a task edit out of the parent file.

Keep parsing, graph checks, transition rules and context selection in a Dart library. It returns values and diagnostics without printing or exiting. A store supplies a consistent snapshot with `get(id)` and `list()`, plus conditional `create(record)` and `replace(id, expectedRevision, record)`. The library exposes operations such as submit and replace section. Only the store deals with paths. Later stores must refuse stale writes and unsupported operations rather than guess at state. Add claims, assignment and verified approval operations when the workflow uses them.

For the small local store, read one snapshot per command under a project lock shared by CLI processes. On write, validate the proposed result against the snapshot, check the target revision again and refuse stale or missing input. Write a temporary file beside the target, flush and close it, then replace the target atomically. Never delete the original first. Clean up the temporary file on failure. The lock coordinates CLI writers, not external editors. Preserve untouched bodies and heading order. Change only the requested body and the metadata the operation owns, apart from newline normalization.

### [commands] Commands and agent context

Use `dandori` as the working executable name. Start at the current directory and use the nearest ancestor containing `.dandori`, or take an explicit project directory with `--root`. For the first create in a new project require `--root`. Do not follow links or junctions out of the store.

| Command | Result |
| --- | --- |
| `check` | Validate the complete store, including archives. Report each error with the item or path, field or line, rule and repair. |
| `show ID` | Return the item, including its acceptance criteria, with the context below. |
| `show PLAN_ID#key` | Return that design block alone with its address and title. |
| `create --summary TEXT --text-file FILE` | Read a plan body starting at the title, with all fixed headings. Generate the ID, draft status, history and seal. |
| `replace ID --section NAME --text-file FILE` | Replace one draft section body. For Design supply the entire set of keyed blocks. Reject extra structural headings. |
| `import ID --text-file FILE --reason TEXT` | Compare a saved hand-edited document with the restored draft and record one section change. |
| `submit ID` or `withdraw ID` | Apply the corresponding transition. Do not accept arbitrary target states. |

Every write takes `--person ID` and, for an agent, `--agent ID`. These names attribute local edits and confer no approval rights. Existing items require `--revision` with the value returned by show. `--dry-run` checks the same inputs and reports the proposed change without persisting it. Accept `--text-file -` for stdin. Read text literally, including quotes, backticks and `$(...)`. Never interpolate it into a shell command. Reject malformed UTF-8 and empty bodies. Validate the entire candidate before committing a change.

For a task, show its text, its parent's and plan's summaries, sibling and dependency IDs, titles and states, and the referenced design blocks. Take the story's references first, then the task's, keeping the first occurrence of each. For a story include its own references. For other items omit inapplicable context. Include child counts for parents. Sort siblings by ID. Give the next legal command, such as a `show` for the first unfinished dependency in list order. When a person must act or the next operation is unavailable, state why instead of suggesting a command that cannot run.

The CLI renders plain UTF-8 text by default. With `--json`, stdout contains one object with `ok` as a boolean, `data` as an object or `null`, and `errors` as an array. Show data contains `id`, `revision`, `text`, `context` and `next`. Context holds the same summaries, lists, blocks and counts as the text view. A block lookup omits unrelated context. Writes return the ID, resulting status and revision, with a preview flag for dry runs. Check returns item counts.

Errors carry the same location, rule, reason and repair in both views. Plain errors go to stderr. Exit with 0 for success, 2 for bad arguments, 1 for invalid data or a refused action and 3 for storage failures.

On Windows, macOS and Linux, use native paths and file operations without a shell or WSL. Accept spaces and Unicode in the project path. Compare IDs and reserved path components exactly, even on a case-insensitive volume. Write LF on all platforms. No tracker, account, network or background process is required.

### [development] Development tools and skills

Commit `mise.toml` with an exact stable Dart SDK version. Use mise tasks for every project command on Windows, macOS and Linux. `mise run setup` resolves Dart dependencies and calls `mise run skills`. Provide `analyze` for static analysis, `format` for Dart formatting, `cli` to run the local entry point and the two test tasks below. CI uses the same tasks and SDK pin.

Commit `tool/dev-skills.json` with the official source repository URL, a full commit SHA and the selected skill names. Start with the Dart team's [dart-lang/skills catalogue](https://github.com/dart-lang/skills) under BSD-3-Clause. Choose these skills for the work in this plan:

| Skill | Where it applies |
| --- | --- |
| `dart-build-cli-app` | Separate stdout and stderr and return the documented exit codes. |
| `dart-add-unit-test` | Test parsing and transitions against small fixtures without starting a process. |
| `dart-run-static-analysis` | Diagnose failures from the analysis task. |
| `dart-use-path-package` | Resolve project roots and archive paths on all three systems. |

`mise run skills` runs `tool/install_dev_skills.dart`. The script uses Git to fetch the pinned commit into a temporary directory and verifies its ID. It copies only the listed skill directories and the upstream license into both `.agents/skills/` and `.claude/skills/`. Use Dart and Git without npm or shell-specific copy commands.

Reject missing entries, links outside the checkout and path traversal. Leave unrelated skills alone. A second run with the same pin and intact copies makes no changes. If a local copy has edits, stop and name the affected files. Remove the temporary checkout on exit.

Keep both install directories ignored. Commit the manifest and installer, never the installed copies. Skills that dandori later distributes to users belong in the product source under version control. The development installer must not write there.

### [tests] How to test the change

Astra writes failing tests after acceptance. Gemini 4 Neon implements against them. Opus 5.5 reviews the plan and the code. If code review needs a fourth round, Astra takes over implementation. These roles apply to this repository, not to users of the CLI.

Run the full suite only on CI, on Windows, macOS and Linux. Never run it on the owner's PC. `mise run test` must require exactly one local target: one test file, a nonblank name filter or a nonblank tag. Reject missing targets, directories and extra arguments before launching the runner. `mise run test-all` must refuse to start unless `CI=true`. Never set that variable to bypass the guard.

Use an in-memory implementation of the store for most tests, including graph checks and command decisions. Keep real filesystem tests to a small integration set. Give each one a single temporary directory and delete it after all handles close. Test future product skills only on CI by observing their behavior. Never match sentences in skill prose.

Use self-contained fixtures in the test tree and files the product ships and executes, including the CLI and its output. Never read this plan, README, AGENTS, other prose or a developer's real store in a test or evaluation. Test the behavior with invented plans. Keep examples that users execute in shipped files. A separate documentation check needs an owner request and cannot gate code changes.

Cover all allowed and refused transitions, wrong actors, stale passes, changed sections, invalid links, blocked ancestors, empty parents and archive collisions. Exercise a literal multiline draft through file and stdin, a valid hand edit, a forged status, two writers on one revision and a failed replacement. Compare plain and JSON facts, including omissions in a task handoff. Run real CLI, pipe, file and lock cases on all three systems.

Assert outcomes and event order, never elapsed time. Wait for readiness, acknowledgements, completed writes, child exit and handle closure before cleanup or reuse. Use no sleeps. Drive deadlines explicitly with one injected clock per test, including every reader, writer, filter and expiry check. A generous outer limit in minutes may stop a hang. Its expiry never counts as a test result. If polling is unavoidable, report what failed to arrive on exhaustion. Never replace an available event with a poll.

Give each test an isolated directory and explicit paths, working directory and environment. Do not change process globals. Keep real OS tests synchronized on events. Count operations in CI and measure speed separately. Retry only setup downloads. Fix a flaky test instead of rerunning it and name the broken rule in the commit or pull request.

## Acceptance

- A complete fixture for each kind passes. Wrong field types, extra keys, duplicate headings, broken fences and duplicate design keys produce located errors. Headings inside a fence do not split a section.
- A task lookup returns its criteria and the requested design blocks once each. It omits unrelated plan text. The same ID resolves after archival. A missing parent, cross-plan reference or dependency cycle fails the check.
- A draft survives creation, section replacement, submission and withdrawal. A stale writer, a failed replacement and a dry run leave the original bytes intact.
- A changed seal stops a write. Import records a valid single-section hand edit after restoration and rejects a status change, a structural change or a change to reviewed text.
- A review with blocking questions cannot pass. An agent acceptance, a mismatched review, an altered locked section and a finished story with an open task all fail validation. No first-release command can accept a plan.
- File and stdin preserve the same literal text on Windows, macOS and Linux. Plain and JSON views agree on content, refusals and the next action.
- Setup installs the pinned skills in both ignored directories without npm. A repeat run preserves unrelated skills and leaves intact copies unchanged.
- The local test task accepts a single file, name filter or tag and refuses an empty target. The full suite task refuses to start outside CI. CI runs the suite on all three systems.

## Open questions

- [blocking] Should accepting a plan freeze the design and criteria as proposed, or may either change without another review and human decision?
- [blocking] Should small changes require all three levels, or should a plan be able to own tasks directly? The proposed parent and context rules require all three.
- [nonblocking] After trying section lookup, does a single plan still cost too much context compared with separate documents?
- [nonblocking] Which local proof of human identity should acceptance require, and how should a team specify multiple approvers? Decide before building approval commands.
- [nonblocking] Should GitHub Issues hold the authoritative plan or only mirror it? Decide before implementing that adapter.
- [nonblocking] Should the installed command be called `dandori` or use a shorter name? The examples use `dandori` for now.

## Notes

The owner's 18 December 2026 decisions set the direction. Ormy's format notes proposed fixed sections, summary and design selection, stable IDs, dated archives, a CLI as sole writer, checked transitions, derived progress and a record of each change. This plan adopts those proposals so a reader can trace a task to the decision without loading the entire plan. It also adopts file and stdin input to avoid shell quoting and limits edits to one section to reduce merge conflicts.

The trial differs on optional depth and the extent of the lock. It also requires a person to import a valid hand edit rather than letting a read change history. The store accepts conditional record writes instead of implementing status rules in each adapter. That keeps the same refusal rules when the storage changes.

The source study of [Compound Engineering](https://github.com/EveryInc/compound-engineering-plugin/tree/406b85c4562de3d415927fccc5e614c6554aab00) showed how one proposal can grow into a plan. [Change 1685](https://github.com/EveryInc/compound-engineering-plugin/pull/1685) removed plan status after stale labels misled agents. Dandori tries a stored status with checked history and computes child progress instead of asking agents to maintain a second account of it.

The study of [Matt Pocock's skills](https://github.com/mattpocock/skills) showed why a workflow can name an operation without naming a tracker. Dandori puts the write in the CLI so the operation can fail before work continues. These studies informed the choices here. No outside code, constants, data model or document structure was copied or translated.
