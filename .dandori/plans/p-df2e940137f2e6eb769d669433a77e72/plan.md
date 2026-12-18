---
format: 1
id: "p-df2e940137f2e6eb769d669433a77e72"
kind: "plan"
status: "done"
summary: "Limit repeat reviews to changes and earlier findings. Check what can block a plan, judge failures against its stated risks and show advice to the owner before acceptance."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:35:48Z"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:41:41Z","section":"Plan"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:41:41Z","section":"Design"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:41:41Z","section":"Acceptance"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:41:41Z","section":"Notes"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:45:04Z","section":"Notes"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:45:04Z"}
  - {"action":"pass","to":"passed","person":"sh1ny","agent":"Opus 5.5","channel":"bootstrap","at":"2026-12-18T15:45:04Z","review":"Orca round 2, commit e3e0ff222a6b26f35439ab14d5e97561b37277e8, pass relayed in dispatch ctx_2a4dadfbf00d","locks":{"Why":"82197a6329e3cfb24611386011e8cc0859e277491025a265138c2dbb4a440db4","What":"8dd33505a87ff21596c24b5e2238988799c33cca4ab41c92bc5a13ade45f4fd5","Plan":"0b5bf48424f17baf34ce4442233c19595f2a0c0b744090d45604bae252005149","Design":"a240614ae89ed92f3e53a48cf19c43df40e40c49bc469e6f319398e2c7bd9a77","Acceptance":"18acff2931c6a2c7267ee210ea0752c7fe7b6d180cd739bee57160970f06929d","Open questions":"5da7ed7e0f73309c91f1dfc9f384d6f194a41e0d4ed8da1c0a33ef256060129f","title":"3a0d1ee50c9f834181b6eb112866a67d9ad1eaf4a5d061c4388290627153de7a","summary":"63dd0db2955517a44b10bb67e47527ae29c8df34f628eab43ff5201408a0dc59","identity":"1bcb68c03008b1c8074a65a2a2345a4ad8de3bb5b29e9aec5d9ebae482d8d82d"}}
  - {"action":"accept","to":"accepted","person":"sh1ny","agent":null,"channel":"bootstrap","at":"2026-12-18T15:48:22Z","pass":8,"assurance":"attested","decision":"Orca item 534, event e13074, 2026-12-18: \"Do you accept the Dandori review-noise plan?\" Answer: \"Accept\""}
  - {"action":"finish","to":"done","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-18T19:55:00Z","reason":"All 9 tasks, 3 stories and the epic are done through the CLI. Opus passed the final code review of PR #3 at df711b0 with every acceptance criterion covered by passing tests, and CI is green on Windows, macOS and Linux. Recorded by Ormy on the owner's explicit instruction (item 535, 2026-12-18)."}
locks: {"Why":"82197a6329e3cfb24611386011e8cc0859e277491025a265138c2dbb4a440db4","What":"8dd33505a87ff21596c24b5e2238988799c33cca4ab41c92bc5a13ade45f4fd5","Plan":"0b5bf48424f17baf34ce4442233c19595f2a0c0b744090d45604bae252005149","Design":"a240614ae89ed92f3e53a48cf19c43df40e40c49bc469e6f319398e2c7bd9a77","Acceptance":"18acff2931c6a2c7267ee210ea0752c7fe7b6d180cd739bee57160970f06929d","Open questions":"5da7ed7e0f73309c91f1dfc9f384d6f194a41e0d4ed8da1c0a33ef256060129f","title":"3a0d1ee50c9f834181b6eb112866a67d9ad1eaf4a5d061c4388290627153de7a","summary":"63dd0db2955517a44b10bb67e47527ae29c8df34f628eab43ff5201408a0dc59","identity":"1bcb68c03008b1c8074a65a2a2345a4ad8de3bb5b29e9aec5d9ebae482d8d82d"}
seal: {"metadata":"62637f854012968fab5fd03341d890bee2c0713bc029d7913249e5e7bed30d88","structure":"bda58046d9a4d8bdb8fc91d24ab93b349add71a3354dd8ed58e4d5d15e5b9f99","Why":"82197a6329e3cfb24611386011e8cc0859e277491025a265138c2dbb4a440db4","What":"8dd33505a87ff21596c24b5e2238988799c33cca4ab41c92bc5a13ade45f4fd5","Plan":"0b5bf48424f17baf34ce4442233c19595f2a0c0b744090d45604bae252005149","Design":"a240614ae89ed92f3e53a48cf19c43df40e40c49bc469e6f319398e2c7bd9a77","Acceptance":"18acff2931c6a2c7267ee210ea0752c7fe7b6d180cd739bee57160970f06929d","Open questions":"5da7ed7e0f73309c91f1dfc9f384d6f194a41e0d4ed8da1c0a33ef256060129f","Notes":"2e83469e7287d3cea510490d115e0c3c52a7d5c9d843bd73229629c010f8d9e2"}
---
# Which findings can send a plan back to draft?

## Why

Correlia's accounts and sign-in design took at least 19 review rounds. The owner judged most findings legitimate and wants to keep the reviewer. A useful suggestion still costs another round if the reviewer has to withhold a pass to record it.

Today `request` takes a reason. The CLI cannot tell whether the reviewer found a way to lose data or wants a clearer example. After the author fixes one line, the next reviewer has no record of which lines the last reviewer saw.

## What

Give the default workflow a way to distinguish a reason to stop from advice the owner should see. Ask the author to describe the risks before review. Require the reviewer to describe what fails and how likely it is. After the first round, send the reviewer the changes and previous findings. Keep advice in Notes and show it before the owner confirms acceptance.

This change covers local plan review. It does not choose a model, dispatch an agent, limit the number of rounds or change code review. It adds no workflow editor, graph runner or new storage backend.

## Plan

Review this proposal under format 1. Astra writes it by hand before the CLI exists. Opus 5.5 reviews it. Only the owner can accept a passing revision. Follow the first plan's bootstrap rules until the CLI exists, then use its commands for every change. Do not create work under this plan before acceptance.

Wait for the first CLI's last task, `t-68bba2eb3aec4379a0e42bdb3b1fe613`, to finish. Before starting implementation, check that `lib/dandori.dart` exports `Workflow`, `const Workflow defaultWorkflow`, `DocumentCodec` and `MarkdownCodec`. Verify that the generic engine reads the status rules, kinds and sections from `defaultWorkflow` and uses `MarkdownCodec` through `DocumentCodec`. If any check fails, stop and report the gap to the first CLI's implementer. That plan supplies these prerequisites. This plan cannot declare a cross-plan task dependency.

Use that CLI to create the work and `next` to select it. Astra writes failing contracts for each change before Gemini 4 Neon implements it. Keep the first CLI's locked tests intact. Opus 5.5 reviews the code.

Build the finding checks and round history first. Then derive the diff, check citations and settle previous blockers. Both need the first CLI's record codec, event replay, conditional writes and command output. Next add the risk section to the default plan and its locks. Finally write advice to Notes and extend the terminal prompt. Enable the new format for creation only when the whole path works.

## Design

### [workflow] Keep review policy in the default workflow

Extend the first CLI's `const Workflow defaultWorkflow` with the plan sections, review commands, event fields and comparison rules below. The default workflow selects the verdict checks for `request` and `pass` and supplies the extra text for `accept`.

The generic engine reads the selected `Workflow`. The CLI registers commands from its steps, so a workflow without a `review` step has no `review` command. Reject that invocation as an unknown command with exit 2. Keep the first CLI's `DocumentCodec` interface and `MarkdownCodec` implementation. Preserve the state transitions, actor checks, exit codes and revision checks.

Let a workflow declare structured fields on an action and run a named check against the record, proposed input and snapshot revision. The check returns diagnostics or the event data and section edits for one conditional replacement. Replay uses the same rules on stored evidence. A read step can select which evidence to return. The engine runs these steps and enforces the declared transitions. It need not know what a finding is. Compare ordered lines without parsing Markdown in the engine. The codec handles encoding, section boundaries and seals. A workflow with no review step needs none of these review fields or checks.

Propose `format: 2` for new default plans. Format 1 rejects extra fields and headings. Keep existing plans, including this one, on their original rules through completion. Keep all work items at format 1, including children of format 2 plans. Resolve the plan's rules by kind and version on every read. Do not offer a version switch on create, silently convert records or invent earlier reviews. The first CLI cannot read a store containing format 2. Upgrade all writers before creating the first such plan.

### [rounds] Save the revision the reviewer saw

Generate `dandori review ID` from the default workflow's read step for a format 2 plan in `review`. Return the full ID, current opaque revision, one-based position of the current `submit` event, round number and review material. Plain text and `--json` under `data` carry the same facts. Give this output to the reviewer instead of `show`. The CLI controls the packet, not what a person can read elsewhere.

A round ends with one `request` or `pass`. Its number is one plus the count of earlier such events on this plan. A withdrawal discards an attempt. A later submission compares against the last completed round, even after `revise`, a reviewer change or several withdrawals. Never use a Git commit, the last edit or a timestamp as the baseline.

Keep `request ID --reason TEXT` and `pass ID --review TEXT`. Require `--text-file FILE` or `--text-file -` on both for format 2, even for a clean pass. Read one UTF-8 JSON object with `id`, `revision`, `submit`, `round`, `findings` and `decisions`. The first four values must match the packet for the current snapshot. Require `--revision` to match too. Use the existing person and agent checks. Reject duplicate keys, extra or missing fields, wrong types and blank required strings throughout. Never treat a free-text reason as a finding.

Add a `report` object to each request and pass event. Store the input above plus `snapshot`, which the CLI builds from the record under the project lock. Store the complete normalized title, summary and each section covered by the pass locks, in document order as name and text pairs. Use the same text boundaries as the digests. Identity comes from the immutable plan fields. Do not copy Notes, history, seals or earlier snapshots into a snapshot.

Keep snapshots in the event so one atomic replacement commits the verdict and the exact text needed to replay it. A sidecar would require a recovery rule for a write that stops between files. At 20 KiB of reviewed text per round, 20 rounds add 400 KiB before JSON escaping and findings. Each event becomes a long line in front matter, and each write rewrites the accumulated history. Accept that cost for local plans with dozens of rounds. Use `review` to read the diff without loading that history into the reviewer's prompt.

The metadata seal covers the event. On replay require the same plan ID, the active submit position, consecutive rounds and a nonblank revision. Validate each snapshot as reviewable content. Recompute diffs, decisions and verdicts in order. Match every pass's locks to its snapshot and enforce the existing current locks. An opaque past store revision is an attestation. Only the original conditional write can compare it to the live revision. Refuse missing or corrupt evidence rather than restarting at round one.

### [findings] Require an example of the failure

`findings` is an ordered array of new issues. Identify each by its round and one-based array position, for example `2.3`. The CLI assigns these IDs. A scenario consists of `likelihood`, `trigger` and `effect`. Each entry has these fields:

| Field | What the reviewer supplies |
| --- | --- |
| `severity` | `critical` for grave harm such as irreversible data loss or unauthorized access, `major` for a required outcome that fails, `moderate` for a limited problem with a workaround, or `suggestion` for an improvement. |
| `class` | `behavior`, `security`, `criterion`, `contradiction` or `other`. |
| `likelihood` | A nonblank account of who would encounter the problem and how often under the stated conditions. Explain any unusual prerequisite. |
| `trigger` | A nonblank example of the input, action or sequence that exposes the problem. |
| `effect` | A nonblank description of the observable result and what should happen instead. For advice, describe the cost of leaving the text as it is. |
| `at` | One citation object with `side` set to `old` or `new`, `unit` set to a comparison unit and `line` set to a positive one-based integer on that side. Cite the line responsible, not a nearby edit. |

Only four classes can block. `behavior` means the shipped product would give the wrong result for a supported use. `security` identifies a breach of a trust boundary. `criterion` shows how the proposal fails a stated Acceptance criterion. `contradiction` names two requirements in this plan that cannot both hold. Explain the boundary, criterion or conflicting requirements in the scenario where applicable. Use `other` for everything else, including preferences about wording.

The CLI checks shape, citations and eligibility. Reviewers judge the scenario, severity and likelihood against the plan's bar. A rare but credible security failure can still block. The CLI cannot verify a probability, detect paraphrases or prove a cited line caused the failure.

### [diff] Compare lines, not whole changed sections

Round one returns all snapshot text with line addresses. Later packets return only the diff and all earlier findings with their decisions and current disposition. Sort IDs by round number, then position, both numeric. Include earlier reviewers' findings even if someone else takes over. Omit full snapshots, unchanged context lines, unrelated event prose and Notes. A reviewer who needs the current risk statement can read Risk in `show ID`. Do not start a fresh full review.

Compare `title`, `summary`, `Why`, `What`, `Risk`, `Plan`, `Design`, `Acceptance` and `Open questions`. Split Design at structural block headings. Use `Design` for the section heading and any gap before the first block. Use `Design#key` for each block heading and its body up to the next block or section. Compare the ordered block keys separately as `Design@order`, one key per line. A move changes the order without reopening the block's text. Use the field or section name for every other unit.

Normalize CRLF to LF. Split at LF, keeping blank lines but no phantom line after a final newline. Compare exact lines within each unit. Match a longest common subsequence. On a tie take equal heads first, then prefer deleting the old head over inserting the new one. Return unmatched old lines as deletions and unmatched new lines as additions in alignment order with side, unit, line and text. A replacement has both. An added or removed unit contributes all its lines. Visit current units in document order with the order list before the blocks, then removed units in old order.

Reject a citation outside its side's snapshot. Round one allows only `new`. Later, accept `old` only for deletions. A new finding on a matched `new` line counts as unchanged even if its line number shifted or its paragraph changed elsewhere. A finding on an unmatched line counts as changed. An empty diff still returns earlier findings. Edits to Notes alone cannot reopen review scope.

### [verdict] Resolve previous blockers before passing

On 18 December 2026 the owner decided that only `major` or `critical` findings in one of the four blocking classes can block. A `moderate` finding cannot block, even in those classes. From round two, route new findings on unchanged text to Notes as advice unless they are `critical` and in a blocking class. Do not reject them for citing unchanged text. The reviewer supplies no blocking flag. For example, changing a retry count does not let a new major complaint about an unchanged filename stop a pass. A newly discovered way to overwrite another user's file on that same line can still stop it if critical.

`decisions` is an array with exactly one entry per blocker still open from the previous round, empty if none. Each entry has the original `id`, a `result` of `open`, `resolved` or `advice`, and a nonblank `reason`. Keep the original finding and citation. An open decision means the same failure still occurs. A resolved decision explains why it no longer occurs. Advice withdraws the objection but keeps the concern for the owner. Never attach a different failure to an old ID. Reject unknown, duplicate, closed, advisory or missing IDs. A new failure needs a new finding. An unchanged outstanding blocker can stay open without becoming critical.

Require `request` if any blocker remains or Open questions contains a `[blocking]` entry. Require `pass` otherwise. Refuse the opposite command and show the open finding IDs, blocking questions and required action. A missing scenario invalidates the report. A refusal or dry run records no round, Notes or status change.

Keep `submit` available for unresolved questions so the author can ask for review before deciding how to answer. If the question alone prevents a pass, accept `request` with no blocking findings. Record the round and its advice, return the plan to draft and let the author answer before resubmitting. The question is part of the snapshot, not a finding that needs a decision in the next report.

### [risk] State what counts as good enough

Insert `## Risk` between What and Plan in format 2. Require four lines in this order, each with a nonblank single-line value after its label. `Users:` names the people and their use. `Threats:` states what to protect and whom to trust. `Scale:` gives the expected workload. `Good enough:` names the outcome that suffices and any limits. Permit blank separators but no other lines. Check on create, replace, import and read. Include Risk in the seal, snapshots and pass locks. Changing it after a pass requires `revise` and another review.

For this proposal the users are local authors, reviewers and the accepting owner. Trust the person controlling the store, not text sent in a report. Guard against stale writes, accidental self-review and misleading terminal output. Expect one local plan at a time with dozens of rounds. A reviewer must be able to keep a real blocker open without making an unrelated suggestion cost another round. Deliberate forgery of local history remains outside the guarantee.

### [advice] Keep the owner's decision separate

When writing `request` or `pass`, append new non-blockers and findings first reclassified as advice to Notes. Sort that batch by original ID. Replace a lone `None.` when adding the first entry. Preserve other text. Write each entry as one indented line with its ID and JSON-escaped finding and decision details. Never interpret reviewer text as headings, fences or terminal commands. The review event authorizes that Notes edit without a second event. Recompute the seal once. The pass remains the last event and Notes stay outside the locks.

At `accept`, derive the complete advice list from history, not editable Notes. Before asking for confirmation on stderr, show each ID once in order with its round, citation, class, severity, scenario and any reclassification reason. Escape control characters in displayed values. Show when the list is empty. Include the same list in the dry-run preview and successful JSON data as `advice`. Preserve the existing prompt details, typed confirmation, attestation warning and fresh checks after relocking. A later Notes edit cannot remove advice from the review record.

After acceptance the owner can choose which entries merit tasks. Use ordinary `create --kind task` with the plan as parent and cite the finding ID in Work. Never create a child during review or require the owner to schedule advice to accept the plan.

### [checks] Exercise the default workflow in isolation

Use invented records in the test tree and shipped executable inputs only. Never read a real plan, repository prose or a developer's store in a test. Test the library in memory with one injected clock per test and the existing terminal interface. Compare plain and JSON facts, including what the packet omits. Try a workflow without review, a mixed-version store and a plan with dozens of rounds. Count stored snapshots and emitted lines rather than timing the run.

Keep a small set of real CLI tests for file and pipe input, locks and atomic replacement. Give each test one temporary directory, absolute paths and an explicit child environment and working directory. Wait for readiness, child exit and handle closure before cleanup. Assert event order, never elapsed time. Use no sleeps or retries of failed tests. Drive deadlines with the injected clock. Reserve real time for a hang guard measured in minutes.

Run `mise run test` locally with one file, name filter or tag. Run `mise run test-all` only on CI on Windows, macOS and Linux. Keep skill tests on CI and check behavior, never prose.

## Acceptance

- Before implementation, the first CLI's last task is done and `lib/dandori.dart` exports `Workflow`, `const Workflow defaultWorkflow`, `DocumentCodec` and `MarkdownCodec`. The generic engine reads the default rules, kinds and sections from that value and uses `MarkdownCodec` through `DocumentCodec`.
- A format 1 plan completes under its original rules alongside a new format 2 plan. Both can own format 1 tasks. A workflow without review needs no report or Risk section and rejects `review` as an unknown command with exit 2.
- Missing or blank scenario fields, invalid classes, malformed citations, duplicate keys, stale packets and self-review fail without writing. Free text alone cannot pass or return a format 2 plan.
- Each eligible class can stop a pass. Moderate findings, suggestions and other classes cannot justify a request. A mixed report records both the blockers and the advice.
- With one blocking question and only advice, `submit` succeeds, `pass` fails and `request` returns the plan to draft with the advice in Notes. After the author answers and resubmits, a clean report can pass without a decision on the question.
- After a restart, withdrawal or revision of a pass, the packet compares with the last completed review. It includes prior findings and decisions but no unchanged body text. Missing evidence fails replay.
- CRLF, repeated lines, moved blocks, a deletion, an edit within one paragraph and a Notes-only change produce the specified addresses and scope. A new major finding on an unchanged line goes to Notes. A critical one in a blocking class can stop the pass.
- An outstanding major blocker survives an empty diff. A pass requires a decision for each previous blocker and no open blocker or blocking question. An unrelated new finding cannot use a closed ID.
- A missing Risk field prevents creation. An imported Risk edit appears in the diff. A changed locked Risk section prevents acceptance.
- Advice survives draft Notes replacement and appears once per ID before confirmation, including advice from a request and a withdrawn objection. Report text cannot inject a heading or terminal control. Acceptance creates no tasks.
- A dry run, a failed replacement and a stale revision after confirmation leave the stored record unchanged by that command. A successful pass with advice permits the owner to accept the immediately preceding pass.

## Open questions

- [nonblocking] Should a later release offer an explicit upgrade for existing drafts? This proposal leaves format 1 plans on their original rules.
- [nonblocking] After trying manual follow-up, does the owner want a command that turns selected advice into tasks after acceptance?
- [nonblocking] Do reviewers need a separate lookup for the original risk statement when they take over mid-review? The default packet omits unchanged text.

## Notes

The owner chose these four changes on 18 December 2026 and moved them to a second plan in item 531 because the first plan was already accepted. The owner also placed review policy in the optional default workflow and set the severity threshold for blockers. The version boundary, comparison algorithm and command details here are proposals for review.

Opus 5.5 raised two implementation details in round 2. Check for an exported implementation of `DocumentCodec` before starting. The gate names `MarkdownCodec`, so the first CLI must export it from `lib/dandori.dart`.

Under the default workflow, `review ID` on a format 1 plan refuses with exit 1. The command exists, but that plan has no structured review record. Exit 2 applies when the workflow has no `review` command.
