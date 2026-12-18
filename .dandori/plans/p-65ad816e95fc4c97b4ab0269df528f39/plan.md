---
format: 1
id: "p-65ad816e95fc4c97b4ab0269df528f39"
kind: "plan"
status: "done"
summary: "Define how dandori stores a plan and its work, then build a local CLI that takes a proposal through review, human acceptance and task execution."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"review","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:44:01Z"}
  - {"action":"withdraw","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z","section":"What"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z","section":"Design"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z","section":"Acceptance"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:49:16Z"}
  - {"action":"request","to":"draft","person":"sh1ny","agent":"Opus 5.5","channel":"bootstrap","at":"2026-12-18T14:56:04Z","reason":"Round 1 requested a complete execution path, work discovery and corrections to the record format."}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z","section":"summary"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z","section":"What"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z","section":"Plan"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z","section":"Design"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z","section":"Acceptance"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z","section":"Open questions"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z","section":"Notes"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T14:56:04Z"}
  - {"action":"request","to":"draft","person":"sh1ny","agent":"Opus 5.5","channel":"bootstrap","at":"2026-12-18T15:04:17Z","reason":"Round 2 requested parent completion guidance, live work edits and portable acceptance tests."}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:04:17Z","section":"Design"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:04:17Z","section":"Acceptance"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:04:17Z"}
  - {"action":"pass","to":"passed","person":"sh1ny","agent":"Opus 5.5","channel":"bootstrap","at":"2026-12-18T15:07:33Z","review":"Orca round 3, msg_71ad64029f19 (ctx_814dd58ddb03), commit dae021c10263d4dfc3839f6fcab394b4a56db807","locks":{"Why":"689df86429f22d1d732b5f04f1a131fcec5a91be6f838892d62de72a1eacbd79","What":"d4449f72171988bd387b2a6340da3c2eecea5cac15baa62b042596acf4d62564","Plan":"4b4b6833a48a60137462b4097d99ce33548515845a5ee703538f0d832d55972b","Design":"856fcfc7b26ae5a4e58cbe3cd4b06c3cb92883220e546247095ab83bb0a17260","Acceptance":"1bf3889dd8a45e7763e499bd2657e85d2324b2dcea1b91d61806dc923872ce9b","Open questions":"140ff6fbd47018a8896a04ab6222bda5ec7fae100b4d6a6de0cf1442ac583690","title":"25656a4e104b37af61dad2264f99348ba007400aae2eb0af2bd85c6508987f6d","summary":"87c61d0395e118b69e196bcf0fe4457b84a9576ac3c29a7290910c549426e767","identity":"925cc775cae4b144649e7871f0fcebf9c600c001058e785d155530fadb220270"}}
  - {"action":"accept","to":"accepted","person":"sh1ny","agent":null,"channel":"bootstrap","at":"2026-12-18T15:10:38Z","pass":20,"assurance":"attested","decision":"Orca item 529, event e12978, 2026-12-18: \"Do you accept the Dandori plan-format plan?\" Answer: \"Accept\""}
  - {"action":"finish","to":"done","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-18T17:55:26Z","reason":"Its done"}
locks: {"Why":"689df86429f22d1d732b5f04f1a131fcec5a91be6f838892d62de72a1eacbd79","What":"d4449f72171988bd387b2a6340da3c2eecea5cac15baa62b042596acf4d62564","Plan":"4b4b6833a48a60137462b4097d99ce33548515845a5ee703538f0d832d55972b","Design":"856fcfc7b26ae5a4e58cbe3cd4b06c3cb92883220e546247095ab83bb0a17260","Acceptance":"1bf3889dd8a45e7763e499bd2657e85d2324b2dcea1b91d61806dc923872ce9b","Open questions":"140ff6fbd47018a8896a04ab6222bda5ec7fae100b4d6a6de0cf1442ac583690","title":"25656a4e104b37af61dad2264f99348ba007400aae2eb0af2bd85c6508987f6d","summary":"87c61d0395e118b69e196bcf0fe4457b84a9576ac3c29a7290910c549426e767","identity":"925cc775cae4b144649e7871f0fcebf9c600c001058e785d155530fadb220270"}
seal: {"metadata":"23d2bf6577d58b98430bfe57926dd919dd3c95407ac0884e5eabc886b0aaba9a","structure":"0e905b313e3fa2c4040e92a9a88b17078e74b91ac2594740ebd08a5874cd58f0","Why":"689df86429f22d1d732b5f04f1a131fcec5a91be6f838892d62de72a1eacbd79","What":"d4449f72171988bd387b2a6340da3c2eecea5cac15baa62b042596acf4d62564","Plan":"4b4b6833a48a60137462b4097d99ce33548515845a5ee703538f0d832d55972b","Design":"856fcfc7b26ae5a4e58cbe3cd4b06c3cb92883220e546247095ab83bb0a17260","Acceptance":"1bf3889dd8a45e7763e499bd2657e85d2324b2dcea1b91d61806dc923872ce9b","Open questions":"140ff6fbd47018a8896a04ab6222bda5ec7fae100b4d6a6de0cf1442ac583690","Notes":"489c9c80e66151292ead6fbd1809d4ea56970df3d872949da73ffdf0ed8deb68"}
---
# The plan format and the first local CLI

## Why

A reviewer needs to see what the author proposed and how the author intends to build it. An agent working on one task needs much less. If both read separate copies of the design, a correction can reach the reviewer and miss the agent.

Keep one plan. Give each part of its design a stable name so the CLI can return the relevant text with a task. Make the CLI check the links and the review record before anyone relies on a status label.

## What

Define version 1 for plans, epics, stories and tasks. Try it first with this hand-written plan. A reviewer can request changes or report a pass. Only the owner can then accept this plan. Break it down after that decision.

Build a Dart library and a local CLI that can take a draft through review, human acceptance and completion. A person can list the work and find a document without knowing its ID. An agent can ask for the next ready task, start it, report a blocker, resume and record evidence of completion. The agent does the work. The CLI selects it and checks each change of state.

The owner decided that acceptance locks everything in the plan except Notes. A plan may own tasks directly or group them under stories or epics, up to three levels deep. Local acceptance requires a person to type a confirmation at a terminal. It records an attestation, not proof of identity.

Include the development setup in the first implementation. Pin Dart with mise, install the selected Dart skills locally and keep full test runs on CI. People using the compiled CLI need none of these development tools.

Defer amendments, archival, automatic agent dispatch, remote trackers and verified team approvals. Keep one local store. No server, tracker account or model subscription is required.

## Plan

Astra writes this plan. Opus 5.5 reviews it. If the reviewer requests changes, the author records the request, revises the draft and submits it again. After a pass, the author appends a `bootstrap` pass event naming the reviewer, with a reference to the review and the computed locks. Copy those locks into the plan's front matter and set `status` to `passed`.

Wait for the owner's decision on that exact revision. Only after the owner accepts, the author checks the locks again and appends a `bootstrap` accept event with the owner's ID, `agent: null`, the pass number and a reference to the owner's decision. Set `status` to `accepted`. Recompute the seal after each write. The author transcribes the decision and cannot make it. Only then may the author create the first child documents by hand. Once the CLI exists, use it for all changes.

After acceptance, Astra writes failing tests. Gemini 4 Neon implements against them. Opus 5.5 reviews the code. If code review needs a fourth round, Astra takes over implementation. These roles apply to this repository, not to users of the CLI.

Start with isolated document fixtures, then check links and transitions in memory. Add the Markdown store and exercise the whole path with a plan that owns one task. Try a deeper plan to check selection and inherited design text. Compare the hand-written plan with one written through the CLI before revisiting the format. Measure how much unrelated text reaches a task and how often edits require another review.

## Design

### [records] Fields shared by all stores

A store returns a record with the fields below, a title and an ordered set of Markdown sections. The section names depend on the kind. The title is a nonblank single line. All fields are required unless a rule says otherwise. Strings use Unicode. Reject unknown fields, wrong types and duplicate keys at every level.

| Field | Type and allowed values |
| --- | --- |
| `format` | Integer `1`. Refuse other versions without rewriting them. |
| `id` | Immutable string. Use `p-`, `e-`, `s-` or `t-` for plan, epic, story or task, followed by 32 lowercase hexadecimal digits. Generate 16 random bytes with a secure source and check uniqueness across the store. |
| `kind` | One of `plan`, `epic`, `story`, `task`. It must match the prefix. |
| `status` | String from the transition rules below. It must equal the last event's `to`. |
| `summary` | Nonblank single line of at most 240 Unicode scalar values. Include it in a child's context instead of copying the parent's body. |
| `owner` | Required on plans only. Immutable nonblank person ID string. |
| `assignee` | Optional on work items only. Nonblank person ID string. Omission means the owning plan's `owner`. |
| `parent` | `null` for a plan. Otherwise the ID of the immediate parent. |
| `depends` | Ordered list of distinct task IDs. Empty except on tasks. |
| `design` | Ordered list of distinct design references. Empty on plans. Any work item may have references. |
| `history` | Nonempty ordered list of events. Append one per write. Never sort by time. |
| `locks` | Map of section names to digests. Required on `passed`, `accepted` and `done` plans and on plans dropped directly from `passed` or `accepted`. Absent otherwise. |

A store also returns an opaque revision for a conditional write. A tracker can use its own version and keep extra fields in metadata. Never use a tracker number, a title or a path as the dandori ID.

A plan can own epics, stories or tasks. An epic can own stories or tasks. A story can own tasks. Tasks have no children. Allow mixed child kinds. A small fix can be one task without empty grouping documents. Find children by `parent`. Require each chain to end at the plan that contains the item. Reject missing parents and invalid kinds.

Create work only under an accepted plan and a live parent. A live item is neither done nor dropped. A closed plan with children must retain its accept event. Only tasks in the same plan can depend on one another. Reject missing targets, self-links, cycles and new dependencies on dropped tasks. A dependency must be done before work starts. Refuse to drop a task while a live task depends on it.

### [markdown] Markdown encoding and addresses

Use UTF-8 without a byte order mark. Accept LF or CRLF and normalize to LF before parsing or hashing. Reject bare carriage returns and NUL. Require a final newline. The first line and the closing line of front matter are exactly `---`. Between them write one `key: value` per line in table order, then `seal` last. Encode values as single-line JSON with unique keys, except for `history`. Write `history:` on its own line, then one line per event with two spaces, `- ` and a JSON object. This subset of YAML keeps dates and IDs as strings and lets a reviewer see the new event without rereading an array.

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

An author is a person or their agent. A reviewer is a person or agent who checks that revision independently of its author. The owner is a person. The CLI checks the current state and prerequisites before writing. There is no general status override. The tables list every change of status. Editing and importing text leave status unchanged.

| Plan action | Before | After | Who and condition |
| --- | --- | --- | --- |
| `create` | Absent | `draft` | Author. Only during the hand-written bootstrap may an author start at `review`. |
| `submit` | `draft` | `review` | Author, after structural checks. Blocking questions are allowed here. |
| `withdraw` | `review` | `draft` | Author, to revise the proposal. |
| `request` | `review` | `draft` | Reviewer, with reasons. |
| `pass` | `review` | `passed` | Reviewer, after all checks pass and no blocking questions remain. Record the review and lock the reviewed text. |
| `revise` | `passed` | `draft` | Author. Discard current locks and require a fresh pass. |
| `accept` | `passed` | `accepted` | Owner, with locks equal to the pass event's locks and no event since the pass. Record which pass authorized it. |
| `finish` | `accepted` | `done` | Owner, after the child check below, with evidence for Acceptance. |
| `drop` | `draft`, `review`, `passed` or `accepted` | `dropped` | Owner, with a reason and no live children. Retain any locks. |

| Work action | Before | After | Who and condition |
| --- | --- | --- | --- |
| `create` | Absent | `open` | Author under a live parent in an accepted plan. |
| `start` | `open` | `active` | Assigned person or their agent, on a task with all dependencies done. |
| `block` | `open` or `active` | `blocked` | Assigned person or their agent, with a reason. |
| `resume` | `blocked` | Previous `open` or `active` | Assigned person or their agent, once the reason clears. Restore the status just before the latest `block` event, ignoring later Notes edits. |
| `finish` | `active` for tasks, `open` for stories and epics | `done` | Assigned person or their agent, with evidence for Acceptance and the child check for parents. |
| `drop` | `open`, `active` or `blocked` | `dropped` | Owner, with a reason, no live children and no live dependants. |

For every owner action compare `person` with the plan's `owner` and require `agent: null`. For assigned actions compare `person` with the effective assignee. Only tasks store `active`. Do not start, resume or finish work under a blocked ancestor. To finish a parent require at least one done child and every other child done or dropped. Do not add children after closure. Show counts by child state at read time. An empty story cannot finish. Closing the last task leaves the story open until someone checks its criteria.

While a work item is `open`, its author or the plan owner can replace its description and Acceptance. The description is Work on a task, Scenario on a story and Outcome on an epic. Identify the author by the `person` and `agent` pair on the create event. These sections freeze on start. Blocking an item also prevents edits to them. Resuming restores the permissions of the previous state.

The assignee or their agent can replace Notes on any live work item, including one that is active or blocked. No other work fields are editable. A done or dropped item is read-only.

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

Require a nonblank `reason` string for request, block, drop and finish. On finish it describes the evidence. A pass requires a nonblank `review` string identifying the review and a `locks` map. Accept requires `pass`, the integer position of the immediately preceding pass, and `assurance: "attested"`. For `bootstrap` acceptance also require `decision`, a nonblank reference to the owner's decision. Allow only the fields specified for each action.

`import` applies only to draft plans. `edit` applies to draft plans, accepted plan Notes and the permitted sections of live work items. Both actions keep the current status in `to`. Check the actor and section against the state at that event, even when replaying a now-closed item.

An author can edit a draft section or the summary. For each edit record `section` as the exact heading name, `Design#key` with the actual key, or `summary`. A person acting directly can import hand edits. Record a nonblank `reason` and `sections`, the nonempty list of all changed level-two names in document order.

Replay events starting at creation. Reject illegal transitions, missing evidence and inconsistent final states. Reject a review by the same pair of person and agent IDs as the latest create, edit, import or submit. This guards against accidental self-review. It does not authenticate anyone. With one agent, let the agent author and submit the plan. The person reviews and passes it directly, then accepts it in a separate action. A person who authored the plan can ask the agent to review it instead.

Check current links and child states against the final records. For example, an active task cannot have an unfinished dependency. A snapshot cannot prove what a sibling's status was at an earlier instant. Check those conditions at write time. Local records attest who acted, much like a Git author name. They cannot prove who controlled the terminal or detect a deliberate rewrite of the record and its hashes.

### [digests] What a review covers

Use SHA-256 over normalized UTF-8 and encode each digest as 64 lowercase hexadecimal digits. For every level-two section hash the complete text starting at the first `#` of its heading and ending just before the next structural level-two heading or at end of document. Include blank lines and the final newline. The Design digest includes every `###` block. Ignore heading-like lines in fences when locating the boundaries.

At pass, put every level-two digest except Notes in `locks`, using the exact heading names. Add `title` and `summary` hashed over their string values without a newline. Add `identity` hashed over the values of `format`, `id`, `kind` and `owner` in that order, separated by LF with no trailing LF. Use decimal for the version. The other plan links are fixed at null or empty.

Store the map on the pass event and on the plan. Clear the plan map on revise and keep the historical event. While locks apply, recompute them on every read and write, including acceptance. Require equality with both stored maps. Reject a locked plan with blocking questions.

Acceptance freezes all plan content except Notes. Status, history and integrity fields change only as prescribed by an operation. Permit an author to replace Notes on an accepted plan without invalidating the decision. Record `edit` with `section: "Notes"` and `to: "accepted"`. Amendments come later.

### [seal] Detecting edits outside the CLI

The Markdown store writes `seal` as a map. Include every level-two digest, even Notes, plus `metadata` and `structure`. For `metadata` hash the complete front matter including delimiters and newlines, omitting only the `seal` line and its newline. For `structure` hash the title line and every structural heading line in order, each with its newline. Require exactly one empty line after the title before the first section. Use the digest of the complete normalized file, including its seal, as the opaque revision.

Check the map on every command. Report invalid structure, metadata changes and the names of changed sections. Never refresh the seal on read. Refuse normal operations on a mismatched record. A person can run `import ID --reason TEXT` on the edited file without restoring a copy. For import only, allow mismatched section digests on that draft if the metadata and structure still match. Require the exact set of seal keys, valid digest syntax, no locks and at least one changed section. Check the full candidate, append one import event and recompute the map. Any other mismatch requires repair from a known good revision. Never import reviewed text or status changes.

### [store] Files, revisions and writes

Use these paths relative to the project root:

```text
.dandori/plans/<plan-id>/plan.md
.dandori/plans/<plan-id>/epics/<epic-id>.md
.dandori/plans/<plan-id>/stories/<story-id>.md
.dandori/plans/<plan-id>/tasks/<task-id>.md
```

Use full IDs without title slugs. Check the directory, kind, filename and parent chain against the records. Reject duplicates and misplaced files. One file per item avoids a shared counter and keeps a task edit out of the parent file. Archive layout, dates and lookup are outside version 1.

Keep parsing, graph checks, transition rules, filtered listing and task selection in a Dart library. It returns values and diagnostics without printing or exiting. A store supplies a consistent snapshot with `get(id)` and `list()`, plus conditional `create(record)` and `replace(id, expectedRevision, record)`. Library operations resolve prefixes, check permissions and validate changes before invoking the store. Only the store deals with paths.

Read one snapshot per command under a project lock shared by CLI processes. If another process holds it, refuse immediately with exit 3 and name the holder if known. Validate the candidate against the snapshot and check the target revision again before writing. Refuse stale input. The lock coordinates CLI writers, not external editors. Never hold it while waiting for terminal confirmation. Reacquire it and recheck the reviewed revision before accepting.

Write a temporary file beside the target, flush and close it, then replace the target atomically. Never delete the original first. On failure remove the temporary file and leave the original bytes intact. On Windows, report a sharing violation from an editor or antivirus as a storage failure with exit 3. Preserve untouched bodies and heading order apart from newline normalization.

### [discovery] Finding work

`list` returns every item with `id`, `kind`, `status`, `title` and `parent` in plain text or as `data.items` with `--json`. Use full IDs and null for a plan's parent. Sort plans by ID. Visit each plan before its descendants, depth first, sorting siblings by full ID. Filter after ordering. No matches is a successful empty list.

Combine filters with AND. `--kind KIND` and `--status STATUS` take exact schema values. `--plan ID` selects the named plan and its descendants. For `--match WORDS`, lowercase the query, title and summary using Dart's locale-independent lowercase conversion. Split on runs of characters other than Unicode letters or numbers. Require each query word to occur as a whole word in either field. Reject a query with no words.

Wherever a command takes an ID, allow the full ID or a prefix with at least eight and at most 32 lowercase hex digits, optionally preceded by its kind marker. Match across the store before applying filters or checking kind. Reject a short prefix as bad input. For no match or ambiguity, refuse with exit 1 and list all matching full IDs in order, including in JSON errors. Resolve each ID in lists and design addresses the same way. Persist only full IDs.

### [commands] Commands and agent context

Use `dandori` as the working executable name. Start at the current directory and use the nearest ancestor containing `.dandori`, or take an explicit project directory with `--root`. For the first create in a new project require `--root`. Do not follow links or junctions out of the store.

| Command | Result |
| --- | --- |
| `check` | Validate the store. Report each error with the item or path, field or line, rule and repair. |
| `list` | Return the ordered rows described in Discovery, with optional filters. |
| `show ID` or `show PLAN_ID#key` | Return an item with context or just the named design block and its address. |
| `create --kind KIND --summary TEXT --text-file FILE` | Read a body starting at the title with all fixed headings. Generate the ID, initial status, history and seal. For a plan set owner to the responsible person. For work require `--parent ID` and allow `--assignee PERSON`, repeated `--design PLAN_ID#key` and repeated `--depends ID` subject to the schema. |
| `replace ID --section NAME --text-file FILE` | Replace a draft section or `summary`, accepted plan Notes, an open work item's description or Acceptance, or live work Notes. Enforce the actor rules in `states` and record one `edit`. For `Design#key` replace only the block body, preserving its heading and siblings. For `Design` supply the complete set of keyed blocks. Reject unexpected structural headings. |
| `import ID --reason TEXT` | Record all changed draft bodies in place under the seal rules. |
| `submit ID`, `withdraw ID`, `revise ID` | Apply the named plan transition. |
| `request ID --reason TEXT` or `pass ID --review TEXT` | Return a proposal for changes or record a passing review and its locks. |
| `accept ID` | Ask the owner to confirm the reviewed revision at a terminal. |
| `next` | Return the first ready task and the same context as show. Allow `--plan ID` to restrict the search. |
| `start ID`, `block ID --reason TEXT`, `resume ID` | Apply the corresponding work transition. |
| `finish ID --reason TEXT` or `drop ID --reason TEXT` | Record evidence of completion or the owner's reason for dropping the item. |

Every write takes `--person ID` and, for an agent, `--agent ID`. Person and agent names are literal, not document prefixes. Use the state tables for authorization. Require `--revision` from show or next for existing items except import, which reads the edited file and uses that snapshot's revision. Creation checks the parent in the current snapshot. `--dry-run` validates and previews a write without persisting it. Accept `--text-file -` for stdin. Read text literally, including quotes, backticks and `$(...)`. Never interpolate it into a shell command. Reject malformed UTF-8 and empty bodies.

For `accept ID`, resolve the full ID or unique prefix as for every other command. Refuse `--agent`, a non-owner, non-terminal stdin, a stale revision or anything other than a valid passed plan. The library takes a terminal interface that reports whether stdin is a terminal, displays a prompt and reads one line or EOF. The CLI connects it to stderr for the prompt and stdin for the answer.

Show the title, full ID, revision and review reference. Require the owner to type `accept ` followed by the full plan ID or a unique prefix of at least eight hex digits on one line. No flag supplies the answer. Refuse EOF or wrong text without writing. After reacquiring the project lock, resolve the typed ID against the fresh snapshot. Reject ambiguity or a match other than the original full plan ID. Recheck the revision, owner, last event and locks before writing. A dry run checks terminal and owner but records no decision.

On success write `channel: "cli"` and `assurance: "attested"`. Say "Local acceptance is attested, not verified" in both output modes. Agents must stop and ask the person to run this command.

### [handoff] Selecting and returning a task

Use list order for `next`. A ready task is open under an accepted plan, has no blocked or closed ancestor and has only done dependencies. Apply the same rule to start. An optional `--person ID` on next limits task results to the effective assignee. Selection does not claim work. Show the assignee and revision so another caller cannot start the same revision twice.

If no task qualifies, return success with no item and explain whether work is blocked, active, assigned to someone else or absent. In the selected plans, find each live story, live epic or accepted plan that has children but no live child. List these parents in tree order even when another person must act.

Show each parent's title and ID. Name the effective assignee for a story or epic and the owner for a plan. Give `dandori finish ID --person PERSON --revision REV --reason EVIDENCE` with the actual ID, person and revision. Ask that person to check Acceptance and supply the evidence. Never mark a parent done automatically.

If the parent or an ancestor is blocked, label finish unavailable until resume. If every child was dropped, explain that finish requires a done child. Show the prerequisite beside the command rather than suggesting it can run now. For an empty parent, suggest creating work instead of finishing it.

Return the item's text including Acceptance, summaries of ancestors in root-first order, sibling and dependency IDs, titles and states, and child counts for parents. Include each ancestor's design references in root-first order, then the item's own. Keep the first occurrence of each reference and use list order within each item. A direct task gets the plan summary once and only its own blocks. Omit unrelated plan text. Give the next legal command or explain why a person must act. On a ready task include the start command with the full ID and revision.

The CLI renders plain UTF-8 text by default. With `--json`, stdout contains one object with `ok` as a boolean, `data` as an object or `null`, and `errors` as an array. Show and successful task data contain `id`, `revision`, `text`, `context` and `next`. Context holds the same summaries, lists, blocks, assignee and counts as the text view. A block lookup omits unrelated context.

For no ready task return `data.item` as null, `data.reason` as text and `data.parents` as an array. Each entry contains `id`, `title`, `kind`, `person`, `command` and `prerequisite`. Use null for a prerequisite that does not apply. Writes return the ID, resulting status and revision, with a preview flag for dry runs. Check returns item counts.

Errors carry the same location, rule, reason and repair in both views. Plain errors go to stderr. Exit with 0 for success, 2 for bad arguments, 1 for invalid data or a refused action and 3 for storage failures.

On Windows, macOS and Linux, use native paths and file operations without a shell or WSL. Accept spaces and Unicode in the project path. Compare IDs and reserved path components exactly, even on a case-insensitive volume. Write LF on all platforms.

### [development] Development tools and skills

Commit `mise.toml` with an exact stable Dart SDK version. Use mise tasks for every project command on Windows, macOS and Linux. `mise run setup` resolves Dart dependencies and calls `mise run skills`. Provide `analyze` for static analysis, `format` for Dart formatting, `cli` to run the local entry point and the two test tasks below. CI uses the same tasks and SDK pin.

Commit `tool/dev-skills.json` with the official source repository URL, a full commit SHA and the selected skill names. Start with the Dart team's [dart-lang/skills catalogue](https://github.com/dart-lang/skills) under BSD-3-Clause. Choose these skills for the work in this plan:

| Skill | Where it applies |
| --- | --- |
| `dart-build-cli-app` | Separate stdout and stderr and return the documented exit codes. |
| `dart-add-unit-test` | Test parsing and transitions against small fixtures without starting a process. |
| `dart-run-static-analysis` | Diagnose failures from the analysis task. |
| `dart-use-path-package` | Resolve project roots and item paths on all three systems. |

`mise run skills` runs `tool/install_dev_skills.dart`. The script uses Git to fetch the pinned commit into a temporary directory and verifies its ID. It copies only the listed skill directories and the upstream license into both `.agents/skills/` and `.claude/skills/`. Use Dart and Git without npm or shell-specific copy commands.

Reject missing entries, links outside the checkout and path traversal. Leave unrelated skills alone. After installation, write a local stamp in each ignored skills directory with the source, commit SHA, selected names and installed file digests. Skip the fetch when both stamps match the manifest and the copies are intact. If a local copy has edits, stop and name the affected files. Remove the temporary checkout on exit.

Keep both install directories ignored. Commit the manifest and installer, never the installed copies. Skills that dandori later distributes to users belong in the product source under version control. The development installer must not write there.

### [tests] How to test the change

Run the full suite only on CI, on Windows, macOS and Linux. Never run it on the owner's PC. `mise run test` must require exactly one local target: one test file, a nonblank name filter or a nonblank tag. Reject missing targets, directories and extra arguments before launching the runner. `mise run test-all` must refuse to start unless `CI=true`. Never set that variable to bypass the guard.

Use an in-memory implementation of the store for most tests, including graph checks and command decisions. Keep real filesystem tests to a small integration set. Give each one a single temporary directory and delete it after all handles close. Test future product skills only on CI by observing their behavior. Never match sentences in skill prose.

Use self-contained fixtures in the test tree and files the product ships and executes, including the CLI and its output. Never read this plan, README, AGENTS, other prose or a developer's real store in a test or evaluation. Test the behavior with invented plans. Keep examples that users execute in shipped files. A separate documentation check needs an owner request and cannot gate code changes.

Cover every transition and refusal, including wrong actors, stale passes, invalid links, blocked ancestors and empty parents. Exercise direct and nested tasks, mixed siblings, filters, prefix collisions and inherited references. Check the finish guidance after closing the last task, story and epic in turn. Edit Notes while blocked and verify that resume restores the state before the block.

Change the last design block and the last section to catch truncated digests. Import two changed draft sections together and reject a forged status, a renamed block and a locked edit.

Test acceptance in memory through the injected terminal interface. Cover success with a full ID and a unique prefix, wrong text, EOF, a different plan, a short or ambiguous prefix, a non-owner and an agent. Change the snapshot while the prompt is open and verify the checks after relocking, including a prefix that became ambiguous. Refusals must leave the plan untouched.

The only required real OS acceptance case pipes stdin and verifies refusal. Add a successful pseudoterminal case only where one is available without new dependencies. Run real CLI, pipe, file and lock cases on all three systems. Test literal multiline file and stdin input, lock contention and two writers on one revision. On Windows hold a file open without delete sharing, attempt replacement and assert exit 3 and unchanged bytes. Compare plain and JSON facts, including omissions in a task handoff.

Assert outcomes and event order, never elapsed time. Wait for readiness, acknowledgements, completed writes, child exit and handle closure before cleanup or reuse. Use no sleeps. Drive deadlines explicitly with one injected clock per test, including every reader, writer, filter and expiry check. A generous outer limit in minutes may stop a hang. Its expiry never counts as a test result. If polling is unavoidable, report what failed to arrive on exhaustion. Never replace an available event with a poll.

Give each test an isolated directory and explicit paths, working directory and environment. Do not change process globals. Keep real OS tests synchronized on events. Count operations in CI and measure speed separately. Retry only setup downloads. Fix a flaky test instead of rerunning it and name the broken rule in the commit or pull request.

## Acceptance

- A complete fixture for each kind passes. Wrong field types, extra keys, duplicate headings, broken fences and duplicate design keys produce located errors. Headings inside a fence do not split a section.
- List returns all four kinds in tree order. Combined filters match title and summary words without regard to case. A unique eight-digit prefix resolves. Ambiguous input lists every match and changes nothing.
- A draft can be submitted, returned for changes, revised, passed and accepted through the injected terminal interface. A full ID or unique prefix must identify that plan after relocking. Wrong confirmation, EOF, an agent, a non-owner, a stale pass and unresolved blocking questions cannot authorize acceptance. Real piped stdin is refused on each OS. The record and output identify local acceptance as attested.
- A child cannot precede acceptance. A direct task can start, block, resume and finish with evidence. The owner can then finish the plan. An unfinished child prevents completion.
- Next selects the first ready task and omits unrelated plan text. A nested task gets each referenced block once in ancestor order. A missing parent, cross-plan reference or dependency cycle fails the check.
- With no ready task, next lists the finish command and responsible person for each parent whose children are closed. It explains any remaining prerequisite and leaves status unchanged.
- The author or owner can change an open task's Work and Acceptance but cannot change them after start. The assignee or their agent can edit Notes while work is open, active or blocked. Replay preserves each edit's status and rejects unauthorized edits.
- Import records every changed draft section in one event and refuses metadata, structure and locked changes. Replacing one design block preserves the others. The last block affects the Design lock. Accepted Notes remain editable.
- A stale writer, a failed replacement and a dry run leave the original bytes intact. A held project lock and a Windows sharing violation return exit 3.
- File and stdin preserve the same literal text on Windows, macOS and Linux. Plain and JSON views agree on content, refusals and the next action.
- Setup installs the pinned skills in both ignored directories without npm. A repeat run preserves unrelated skills and leaves intact copies unchanged.
- The local test task accepts a single file, name filter or tag and refuses an empty target. The full suite task refuses to start outside CI. CI runs the suite on all three systems.

## Open questions

- [nonblocking] After trying section lookup, does a single plan still cost too much context compared with separate documents?
- [nonblocking] What evidence should a team require for verified approvals, and how should it specify multiple approvers? Decide before implementing shared approvals.
- [nonblocking] Should GitHub Issues hold the authoritative plan or only mirror it? Decide before implementing that adapter.
- [nonblocking] Should the installed command be called `dandori` or use a shorter name? The examples use `dandori` for now.

## Notes

The owner's 18 December 2026 decisions set the direction. This plan adopts Ormy's proposal for fixed sections, stable IDs, short summaries and design selection so a reader can trace a task to the decision without loading the entire plan. The CLI checks transitions and records each change so agents cannot update status independently of the work. File and stdin input avoid shell quoting. Replacing one section at a time reduces merge conflicts.

The owner adopted Ormy's optional depth so a small change needs no empty epic or story. The owner expanded the proposed Why and What lock to everything except Notes. Changing the design or a criterion can invalidate the review. Amendments must preserve the earlier decision and explain the change, so they wait for a separate design.

Unlike a progress count, `done` on a story or epic records that someone checked its own criteria. Store that decision and derive the counts. Use a digest per section instead of one file hash to identify hand edits. Require a person to import valid draft edits so reads never change history. Keep state rules in the library and conditional writes in the store so adapters cannot disagree on transitions. Defer dated archives until a later change defines how to retire a plan.

The source study of [Compound Engineering](https://github.com/EveryInc/compound-engineering-plugin/tree/406b85c4562de3d415927fccc5e614c6554aab00) showed how one proposal can grow into a plan. [Change 1685](https://github.com/EveryInc/compound-engineering-plugin/pull/1685) removed plan status after stale labels misled agents. Dandori tries a stored status with checked history and computes child progress instead of asking agents to maintain a second account of it.

The study of [Matt Pocock's skills](https://github.com/mattpocock/skills) showed why a workflow can name an operation without naming a tracker. Dandori puts the write in the CLI so the operation can fail before work continues. These studies informed the choices here. No outside code, constants, data model or document structure was copied or translated.
