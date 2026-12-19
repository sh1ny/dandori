---
format: 2
id: "p-300f69905e03abb1b3a1723dcb95bbdf"
kind: "plan"
status: "review"
summary: "Use design triage and code changes to choose reviewer skills. Ship and install workflow skills, require review and CI evidence before story closure, record approval channels and exercise a custom workflow in native CI."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T11:54:07Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T11:54:12Z"}
  - {"action":"withdraw","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:00:54Z"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:02:57Z","section":"Why"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:02:58Z","section":"What"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:03:02Z","section":"Risk"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:03:04Z","section":"Design"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:03:06Z","section":"Acceptance"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:03:07Z","section":"summary"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:03:09Z"}
seal: {"metadata":"f5ffe9f6aeb67ea7e8d43a3add7015231ad4579aba94f63de86259861379e39a","structure":"f53738faed48abd2f966e9430ac657ae267e6583c0af193011b4815257f8ec98","Why":"d2f894b0afbfab70623d656d988c5bd243616cbefc020f114226e7a87e1744d7","What":"ba88b15bf4f36792deec4f1b4f16055f535b0d81e54ac5f974b52ebb2c8ba8b6","Risk":"88311b176ac3821e0e30bb4e8c0d60f39f271dd9dde577df0a8dfecf0d95f1bd","Plan":"564a1d9ff565c20e9f3db85e840a75f456e22ac1bb42752c95b59b84dfecdf15","Design":"2cf5dff889a1b7b587f81e55d8f030c859a18c66a11ccf4aa23a533b2d62e811","Acceptance":"a20151645e7e6e2c3e713772b9e3ce55ba9c65d74aad5e677d6880f8fdd6f58e","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Code review in the default workflow, with optional reviewers

## Why

During the workflow build, an implementer finished stories and their epic before review, while CI was red. The record said tests passed. The review rounds and the rule about changing implementers after three rounds lived in a coordinator's messages. A new coordinator could not tell which code had passed, who had checked it or whether the next round needed a different implementer.

A small fix needs a correctness check. A change to how the CLI calls a plugin deserves a design that explains the process boundary and a reviewer who checks it. Make the same risk decision drive both. When a host hands the work to another agent, the new agent should be able to find the right instructions without the coordinator pasting them into a message.

## What

Make code review a step between the last task and story completion in the shipped YAML. Require a passing review and evidence of a successful CI run for the reviewed code. Keep the story live while either is missing. Let teams change the reviewers, their skills, the round limit and the way out of a failed round by patching the workflow.

Have the planner check the code for the same six triggers at proposal and breakdown. A hit requires a fuller design and raises the minimum review coverage. Let the submitted diff raise that minimum, never lower it. Ship versioned skills beside the workflow, install them for Claude, Codex, OMP and agy, and name the skill to load at each handoff. Each reviewer gets its own skill.

Let a workflow choose how the owner can approve a transition. Keep the typed terminal prompt. Let an explicitly trusted plugin report an owner's answer from another channel without pretending someone typed it at a terminal.

Run a different workflow through the native CLI on every CI platform. Give each pull request run a chance to finish.

No model calls, agent scheduling, automatic fixes, breakdown review, parallel task selection, persistent plugins, tracker integration or store other than Markdown. A task directly under a plan or epic still needs triage but has no story gate. This is not a branch protection rule. Requirement scenarios with a CLI-checked test map, assumptions and person-only tasks belong to the next plan.

## Risk

Users: Local maintainers, planners, implementers, reviewers and hosts coordinating one story at a time in a Git checkout. Teams choose their workflow, approval sources and trusted binaries.
Threats: Stop accidental self-review, skipped checks, stale reports, wrong-run evidence, approval of the wrong revision and overwriting local skills. Trust the chosen policy and skill authors, local Git, supplied base, reviewer and CI attestations and granted providers. Pins detect drift, not harmful instructions. A terminal answer does not prove a human typed it. A provider reports what it observed, not proof of identity. An agent deliberately posing as the owner, a lying host or a rewritten store is outside this guarantee.
Scale: Hundreds of records, a handful of reviewers, usually one to three rounds and changes of hundreds to a few thousand lines. Keep source in Git, not a copy per reviewer in Markdown. Require the relevant commits locally for live review, not for history checks.
Good enough: A fresh process can explain who must act, which code was checked and why a story cannot close. Invalid or stale input changes nothing. A run link and a success declaration are auditable evidence, not an independent query of the CI service. No promise that a heuristic finds every risky change or that a reviewer found every defect.

## Plan

Astra submits this plan through the CLI. Opus 5.5 reviews the plan packet. Only the owner accepts the passing revision. Do not break it down before acceptance. Then use dandori for every record change and `next` to select work. Astra writes failing behavior tests before Gemini 4 Neon implements. Opus 5.5 reviews the code. If a fourth round is needed, Astra takes over implementation. These names belong to this project, not the shipped rules.

Start with the native counterexample and the CI scheduling change so the rest of the work gets useful feedback. Exercise the new story path in memory before switching creation to it. Keep this build's own reviews and CI evidence in the coordinator's hands until the new rules ship. Check the real store separately at cutover. Never migrate it to make a check pass.

## Design

### [triage] Why this proposal needs the full design

All six apply here. The installer and Git reader add components. Skill receipts and review events persist state. A process can finish against a stale snapshot. YAML, Markdown and provider requests cross boundaries. Diff and history size grow with the work. Approval and installation affect trust. Today `lib/src/engine.dart:2302-3046` stages transitions around external calls, `lib/src/plugin_transport.dart:231-303` resolves grants, `lib/src/graph_eval.dart:85-125` counts historical crossings and `tool/install_dev_skills.dart:26-104` publishes development skills. The design below separates the new workflow resources from those local copies. This proposal stays on the current format 2.

### [workflow] Keep policy in the selected workflow

Extend schema 1 with optional, closed declarations. Update the runtime defaults where needed, strict loader, immutable public model, patch selectors, registry contracts, help and bundled YAML together. Use the same compiled definition in the library and native CLI. A workflow with no reviews or approvals needs no new fields, commands, Git access or providers. Preserve the existing plan review packet, finding rules and plan return budget.

Create default plans at record format 3, stories and tasks at 2. Keep plan formats 1 and 2, work format 1 and their existing paths, event shapes and completion rules through closure, including old live stories. Epics stay at 1. No version switch on create. New tasks under old parents still need triage. Do not invent evidence, upgrade files on read or infer that an old story passed code review. Show the legacy completion rule in guidance. Upgrade all writers before creating new formats.

Use named read, preparation, gate and replay handlers. Bind the rating fields, advice section, evidence, step and transition references by ID. The engine supplies the snapshot, typed inputs and actor, selects one edge and commits one item. It does not branch on story, reviewer names, command strings, status spellings, CI hosts or agent brands. Extend read bindings to declare arguments such as reviewer ID. Parse structured file or stdin input once and share the validated facts with edge selection and preparation. Do not make a trigger choose the edge after selection.

Reject unknown keys, duplicate IDs, wrong types, broken references, incompatible formats or handler roles, unbounded cycles and conflicting writers before a write, even in an empty store. Apply existing ordered append, remove and scalar set operations by ID, checking references after composition. Mark new ID lists as patchable. Give located errors. Keep mandatory evidence, actor checks and approval outside negatable predicates and ordinary action outputs.

### [levels] Use one triage for design depth and review risk

Declare an ordered list of levels, a fixed checklist of trigger IDs with level references and a design profile in YAML. The shipped levels are low (1), medium (2) and high (3). The planner inspects the affected code, callers and data before answering every row for the plan, then repeats the check for each task's own scope. An uncertain answer counts as a hit. Do not infer safety from a short diff.

| Trigger ID | When it applies | Minimum |
| --- | --- | --- |
| components | Introduces a module or runtime participant, or coordinates three or more existing ones. | medium |
| state | Adds or changes durable data, cached results or a lifecycle with at least three states. | high |
| concurrency | Completion order matters, including overlapping calls, retry, timeout or background work. | high |
| boundary | Changes what another caller, process or reader must understand, including public APIs, IPC, stored formats and migrations. | high |
| volume | Input, retained data or repeated work can grow without a fixed ceiling. | high |
| harm | A mistake could expose access or user data, lose money or destroy information. | high |

Use a required first `Design#triage` block on new plans and a required `Triage` section before Work on new tasks. Each contains one row per configured trigger in order, for example `boundary: yes | lib/src/plugin_transport.dart:303 | Changes the provider reply`. Split at the first two separators. Require `yes`, `no` or `unsure`, a nonblank inspected location and a reason, including for no. Use a proposed path with a `new:` prefix for work with no existing location. Reject unknown, repeated, missing, blank or malformed entries. Check the structure, not the truth of a claim. Show the computed tier, risk, reasons and citations. Do not store a second editable risk label.

With all no answers the design is light. Require nonempty `context` and `decisions` blocks after triage: what exists, what will change and why. With any hit the design is full. Also require `interactions` (components, boundaries and order), `state` (durable changes, ownership and recovery), `limits` (growth and failure costs) and `verification` (how to check the risks). Allow a reasoned inapplicability statement in an individual block, not a missing block. Extra keyed blocks remain legal. Keep the four-line Risk bar in both tiers. The workflow names the required block IDs for each tier.

For tasks, add a `Design detail` section after Triage with one labeled entry per required block for that task's tier. Each value is either nonblank local detail or a typed reference to a matching block already in the task's design links. Resolve references within the accepted plan. A full task under a light or legacy plan supplies missing detail locally. A low-risk task in a large plan need not repeat the whole plan design. Keep the plan tier for the proposal, not as a blanket floor on every child. Require immutable `complexity` via `--field` as a JSON string: simple (1), involved (2) or complex (3). Seal the task's checklist and detail at creation; do not allow edits to those sections. Complexity can require more review but cannot cancel a trigger or determine design depth.

Validate plan triage and dependent blocks together on create, whole Design replacement, individual edits, import, submit, pass and decode. Use whole Design replacement when changing tiers requires several blocks at once. Include all of Design in the existing plan diff, snapshots and locks. Validate task scope on create and decode. Keep the definition used by a record stable: changing required rows, ranks or sections incompatibly requires a new format or restoring the compatible policy. Never reinterpret an old absence as a low rating.

### [raises] Raise coverage from the submitted work

Start each task at the highest level of its hits, or low for none. Take the higher of that and complexity, then the maximum across the story's completed tasks. Show contributing task IDs and ratings. Dropped tasks do not count as completed. Review the whole story diff, including code left by a dropped task. Refuse missing required data rather than guessing low.

At each submission evaluate the cumulative base-to-candidate diff. Union the recorded task hits, earlier submission hits and new code signals, including withdrawn attempts. Take the maximum of the breakdown floor, earlier effective rank and all new signals. Persist rule ID, matched path or count, mapped trigger, proposed rank and result. Never rewrite a closed task or lower a rating. Attribute a signal to the story, not to an arbitrary child. When a new hit requires full detail absent from the tasks, require the missing labeled entries in the submission JSON as a story design supplement before admitting review. Reuse earlier supplements and include them in the receipt and packet. No amendment of an accepted plan.

Ship patchable rules with these defaults: at 100 added plus deleted lines raise to 2, at 400 raise to 3. Count a replacement as deletion plus addition. Size alone raises review coverage, not a claim about a particular design trigger. Map a changed path with an `auth`, `security` or `permissions` component or filename stem to harm. Map `lib/src/plugin_transport.dart` and an added line containing `callPlugin(` or a YAML plugin binding such as `name: provider.action` to boundary. Use slash-separated paths, ASCII case folding for paths and literal, case-sensitive call markers; define the binding match as `name:` followed by optional spaces, a provider ID, a dot and a local handler name. Check deleted paths too. These are conservative signals, not language analysis. Give rules IDs and typed path, added-text, binding or count matchers, not executable expressions. Reject nonpositive thresholds and unknown triggers or levels. Permit a submitter to add missed hits with a citation and reason, never subtract them.

### [skills] Ship the instructions with the workflow

Add a `skills` list beside the workflow's other ID lists. Each entry has a stable ID, exact quoted version `major.minor.patch`, relative source directory and SHA-256 content pin. A step's optional `skill` names one entry. Use a single `SKILL.md` per skill in this release, with matching name metadata. Hash UTF-8 bytes after LF normalization, reject invalid text, missing files, duplicate names, version ranges and pin mismatches. Ship the default sources under `lib/workflows/skills/<id>/` next to `default.yaml`, never under development install roots. Bundle them with the YAML for offline native use. Resolve bundled sources from the package, not the caller's checkout.

Resolve a custom skill relative to its declaring YAML file. For patches the layer that supplies the directory owns its base. Append a skill and bind it, or remove and append the same ID with a new version, source and digest to replace it. Reject absolute paths, traversal, links, junctions, unsafe names, case collisions and dangling final bindings. Require a new version for changed bytes under an installed ID. Include referenced sources in configuration freshness checks. Never fetch, execute or install a skill on load. The public loader accepts named resources so library callers need no ambient checkout.

Ship step skills for planning and triage, plan review, breakdown, task work, code submission and fixes, collecting reviews, and closure. Reuse one skill across matching steps. Keep human decisions explicit; a skill cannot authorize an actor. Bind the five reviewer skills separately. A custom step may have none. In plain text and JSON, `show`, `next`, waiting parents and last-child guidance give the current step's skill ID and exact version, or no skill, plus an installation hint. For a ready task identify the work skill before start. A review step lists the selected reviewer skills as well as the collection skill. Do not dump prompt bodies into every handoff. `code-review --reviewer` also returns the exact pinned instructions for that assignment. The host chooses how to load them.

### [setup] Install only on an explicit request

Add `dandori setup --agent claude --agent codex --agent omp --agent agy` with one or more distinct targets, plus `--dry-run`, `--json`, root and workflow selection. Here `--agent` selects an installer target, not a record actor. Use the same composed resources and pins as discovery. Do not need a record, a model, a provider launch or a network connection to install skills. Validate resource bindings without resolving live handlers for setup. Show the workflow, sources, versions, digests and destination paths before installation in preview. Tell users to inspect project-supplied skills before trusting them.

Install Claude and OMP into project `.claude/skills/<id>/SKILL.md`, Codex and agy into `.agents/skills/<id>/SKILL.md`. Deduplicate shared destinations. No global writes. Keep the repo's `mise run skills` and its stamp independent. Use a separate per-root product receipt listing managed IDs, versions, source pins and installed digests. Never take ownership of an unrelated directory or overwrite user changes. Check every source, destination and receipt before publication. Refuse unsafe paths, conflicting pins and modified or unexpected files with a precise repair message. Stage verified bytes, replace each managed skill safely and record completed installs. An unchanged repeat writes nothing. Repair missing managed files, update intact older versions and remove obsolete intact managed copies on explicit setup. Preserve unrelated skills. On interruption report completed roots and recover staged work from a journal on the next setup without discarding local edits. Do not promise atomicity across roots.

### [reviewers] Decide who must return a report

Add a top-level `reviewers` list. Each definition binds a stable ID to a shipped skill and one or more attachments with a step reference and condition. The skill is the sole source of instructions. For example:

```yaml
reviewers:
  - id: correctness
    skill: dandori-correctness
    attachments:
      - {id: main, step: story-review, when: always}
  - id: simplicity
    skill: dandori-simplicity
    attachments:
      - {id: main, step: story-review, when: minimum, rank: 2}
```

Allow one attachment per reviewer per eligible step. Only `minimum` takes a rank. The default step selects in declaration order. Correctness always runs. At rank 2 add simplicity and adversarial; at 3 also add security and performance. Adversarial asks for an ordinary interruption, bad ordering or mistaken assumption that defeats the intended outcome. Security checks whether the change respects stated trust and permission boundaries. Performance traces repeated work and memory growth at the plan's scale. Simplicity and performance preferences alone are advice. Use original instructions. The [Compound Engineering reviewer catalogue](https://github.com/EveryInc/compound-engineering-plugin/blob/main/skills/ce-code-review/references/persona-catalog.md) informed the choice of checks, not the execution model.

The step's `selection` is `default`, `explicit` or `auto`. Always include `always` and every met minimum. In explicit mode add a configured ID list, in auto mode add the host's choices and nonblank reasons from the submission. Neither can subtract from the floor. Reject duplicates, unattached choices and choices supplied in the wrong mode. Keep earlier selections through subsequent rounds so someone owns every open objection. Record all applicable reasons, including carry-over. A step requiring reports needs at least one unconditional reviewer. A different workflow can omit the step entirely.

Ship `dandori-correctness`, `dandori-adversarial`, `dandori-security`, `dandori-simplicity` and `dandori-performance`. Correctness traces the outcome seen by a caller through success and failure. Simplicity checks for duplicated rules that can diverge. For example, set `reviewers[id=simplicity].skill` to a new skill ID, remove `reviewers[id=performance]` or append a new definition. Fix references in the same composition. No Dart edit or model configuration.

Snapshot the resolved review policy, including reviewer definitions, order, thresholds, round routing and all eligible reviewer skill IDs, versions, digests and normalized instructions once at first submission. Include roles that might join later. Use that policy for the life of this review, including fixes and handoffs. Validate the stored pins on replay. If an installed version differs, tell the host to load the packet's pinned copy, never silently substitute the new skill. New stories pick up later changes. Keep referenced graph operations and handler versions compatible or refuse with a repair diagnostic.

### [cycle] Count verdicts, not calls

The new story starts open. Its assignee runs `submit-code` with the story revision and a JSON file naming the base and candidate commits and any auto choices. Require no blocked ancestor, at least one done child and all other children done or dropped. Record the submitter as implementer. Freeze the child set, Scenario and Acceptance from first submission. Allow additions and edits to scope only before that point. Corrections are work on the live story, not edits to closed tasks. Keep Notes editable by the assignee on live steps. Keep ordinary block and resume before submission; after submission show the precise waiting step instead. Owner drop with reason and no live children remains available at every live step, distinct from success.

| From | Action | Destination and evidence |
| --- | --- | --- |
| open or fixing | submit-code | review, with the candidate, effective level, roster and packet inputs |
| review | request-code | fixing if another attempt is allowed, otherwise the configured limit exit; commit the blocking round either way |
| review | pass-code | reviewed, with the complete clean round, even on the last allowed attempt |
| review | withdraw-code | fixing, with a reason; discard the unreported attempt |
| reviewed | revise-code | fixing or the limit exit, with a reason; invalidate the pass before changing code |
| handoff | reassign-code | fixing, with the owner's reason and a different implementer |
| reviewed | finish | done, with acceptance evidence and a matching successful run |

Use the effective assignee's person and optional agent for submission, withdrawal, revision and finish. Pin the implementing pair on first submission and require that pair on resubmission until reassigned. The owner acting directly names a replacement agent for the same responsible person, or that person directly, with a pair distinct from the outgoing one. Do not rewrite assignee metadata. The host arranges the swap. Reviewers submit verdicts as described below. Guard progress against blocked ancestors. Never close the epic while the story is live.

Bind a single transition per command per format, with multiple source edges where needed. Reuse the structured `report` input binding for distinct command-specific JSON shapes rather than aliasing `--text-file` to competing evidence fields. Withdrawal and revision take `--reason`; reassignment takes `--reason` and a JSON object naming the new pair. Record the selected release and implementing pair in protected history. No ordinary action may supply the review facts.

Declare `roundLimit: 3` on the review policy. Count committed requests and passes since the last authorized handoff, not packet reads, reviewers, failed writes, withdrawals or block events. Keep a second, consecutive story-wide round number. Route a request with the named last-attempt predicate first and ordinary correction as fallback. A third request enters handoff, not a fourth attempt. A pass on round three can finish; revising it needs the same handoff. No reset of findings, level, base or global round on handoff. A workflow may route instead to a person-only decision step with a reasoned authorization for another batch or drop. Express destinations, authorized actors and the batch-start transition in data. No automatic override to pass.

Keep the graph's separate lifetime bound. Mark every return to fixing, including withdrawal, revision and handoff release, with a shared `code-returns` loop, limit 100. A loop limit counts crossings, not visits. Test the round condition before selecting an edge, not by exhausting a loop and expecting fallback. At the lifetime bound explain the refusal and legal exits (owner drop or compatible limit patch). Replay both counts and the chosen route across restarts. Reject a zero round limit or a route that admits another attempt without the declared release.

### [candidate] Identify the code once

Use an injected read-only comparison source with a local Git implementation for the default code step. Take full commit object IDs, not moving branch names. Require the base to be an ancestor of the candidate and keep it fixed for the story. The host chooses the starting point before the story's changes. Require the candidate to be the checked-out commit at submission. Compare complete tracked trees excluding only `.dandori/plans/` and the transient store lock. Include workflow, CI and test changes. Record the ordered path, mode and blob differences and a digest of the candidate tree outside those exclusions. Record-only commits after submission may advance HEAD without changing that digest. This avoids making the review event itself require a new review.

Compare raw blobs without executing diff drivers, filters or checkout scripts. Treat moves as deletion plus addition. Use exact UTF-8 lines with the existing review line matching and tie rules, preserving meaningful end-of-file changes. Represent mode, binary, link and submodule changes by a synthetic metadata line with old and new object information; raise opaque changes to rank 3. Never follow a link. Fail explicitly on unavailable objects, unreadable paths or incomplete comparisons. Do not silently truncate. The subject is committed code, not untracked or uncommitted changes. Say so in the packet and finish output.

Before a verdict or finish require the current committed tree to match the submitted digest. If different, direct the implementer to withdraw or revise, then resubmit. Allow these recovery actions without a matching tree. For live Git or provider work capture the immutable snapshot, release the store lock, obtain results, then recheck input identities, store membership, revisions and configuration before one conditional replacement. Treat movement during observation as stale. No retries. Git and the store do not share a transaction; the receipt identifies the observed commit, not a promise about later checkout state.

Keep one comparison receipt per submission: base, candidate, previous completed candidate if any, tree digest, changed paths and blob IDs, line counts and changed ranges on each side, matched signals, child IDs and ratings, implementer, selected IDs and reasons. Include the cumulative comparison for ratings and the round comparison for citations. Keep current line counts for every file touched in the story, even on an empty round diff. Limit citations to that set plus deleted units in the round. Do not put source blobs, raw diffs or one history copy per reviewer into Markdown. Reconstruct packet text from the named objects and check it against the receipt. Replay checks stored ranges, references, counts, policy decisions and graph facts offline. It cannot prove the historical Git observation. A missing commit prevents a live packet, not `check` on a fresh shallow clone.

### [reports] Give each reviewer a packet and combine one round

`code-review ID` lists required IDs and reasons. With `--reviewer ID` return only that assignment: instructions, story ID and revision, one-based submit position, global and batch round, reviewer ID, base and candidate, comparison reference, level and reasons, story criteria and the plan's risk bar when present. Include the base-to-candidate changes on round one. Afterwards send only changes from the last completed candidate and prior findings, decisions and dispositions across reviewers. Keep stable context separate from changed code. No unchanged source, abandoned baseline, unrelated history or Notes. Reject an unselected ID. Read-only calls dispatch nothing.

A lead reviewer sends `request-code` or `pass-code` with the current revision and one strict JSON object via `--text-file FILE` or `-`. It contains the packet identity (story, revision, submit, round and candidate) and exactly one report per selected ID, even when clean. Each report echoes that identity and reviewer ID and gives `person`, nullable `agent`, `findings` and `decisions`. Require the acting lead to match one report. Exclude the submitting implementer and the recorded actors who finished the story's completed tasks from reviewing their work. Compare person and agent pairs. Store the excluded pairs with the submission. One independent actor may cover several roles. Record roles separately. The host collects the reports; partial delivery, a missing role, self-review, stale identity or a malformed report commits nothing.

Reuse the plan finding validator, not a second severity scale. Require `class`, `severity`, nonblank `likelihood`, concrete `trigger` and observable `effect`, plus `at` with side, unit and positive line. Use repository path and unit kind (content or metadata) as an unambiguous unit. Allow old only for deletions and new within the candidate, including unchanged lines. Only critical or major behavior, security, criterion or contradiction findings can block. Round one covers the story changes; treat a citation outside those changes as out of scope on round one. From round two a new major finding on unchanged code is advice. A critical one in a blocking class can still block. Match moved line numbers within a file by the existing line diff. Reviewers judge the scenario, not the CLI.

Order reports by roster, findings by input order. Assign IDs by global round, role and one-based position. Preserve distinct observations, never merge prose by similarity. Each role decides exactly its own prior open blockers, even after an actor change: open, resolved or advice with a nonblank reason. Reject missing, duplicate, foreign or already closed IDs. An old blocker can stay open on an empty diff. Require request if any blocker remains and pass otherwise. Append escaped advice to Notes in the same write, preserving history as the authority. Seal and replay the complete round, including clean participants, decision reasons and disposition. No pass by free text.

### [finish] Show what remains before closing

Retain `finish --reason` for acceptance evidence. On the new story also require structured input with the latest pass position, reviewed candidate, CI run URL, tested commit and conclusion. Accept only `success`, an absolute HTTPS run link with host and nonempty path, and the exact reviewed candidate as tested commit. Reject credentials in the URL. The host supplies the run testing that commit, not a badge, branch URL or a different merge result. The CLI checks shape and equality, not the page contents. Store the link, commit, result, actor and pass reference. A rerun on unchanged code can supply success without another review. Changed code needs a new pass. Recheck children, ancestors, active pass and current tree. Replay refuses missing, superseded or mismatched evidence.

Show the next legal step in help, `show`, `next` waiting parents and last-child guidance in plain text and JSON. Give the actor, revision, command, required input, round and limit, missing roles or blockers, handoff reason or missing CI evidence as applicable. Never offer finish on an open story as though the last task were enough. Do not claim to know CI state before evidence arrives. Show advice and the recorded run from history. Reads and previews do not prompt, dispatch reviewers, claim tasks or advance a round.

### [approval] Record how the owner answered

Give an approval-bearing transition an ID-addressable allowlist of channel bindings, for example `[{id: terminal, provider: terminal}]`. The shipped plan accept transitions allow only terminal until a team opts in. A patch can append `{id: orca-item, provider: orca.answer}` or `{id: github-review, provider: github.review}` and declare the provider. Bind channel IDs to exactly one source. Reserve the built-in terminal and historical CLI and bootstrap channels. Reject unknown, duplicate, conflicting or empty bindings. Preserve existing custom terminal guards. Approval is a protected prerequisite, never a normal action writing an answer.

Without a selector use terminal if allowed, otherwise require an explicit selection. `--approval-channel` selects a configured source, not a claim that approval occurred. External selection also takes an opaque `--approval-ref` identifying the decision to look up, never the answer. Reject mixed input, disallowed channels and fallback after a refusal. Require the owner person with no agent, the immediately preceding pass, matching locks and revision. Keep advice visible before the decision: expose the same review, advice and exact subject in a read-only approval request for hosts to present. The terminal still shows these before requiring the typed action and unambiguous ID on a real TTY. No flag, pipe or plugin can supply terminal text.

Extend the existing one-shot plugin protocol with an optional `approvals` descriptor list of unique local names and an `approve` lookup method. Keep existing check/action binaries valid. Resolve names against explicitly granted `--plugin ID=ABSOLUTE_PATH` executables. Use the same handshake, strict framing, caps, deadline, minimal environment and cleanup. No path in YAML, inherited credentials, terminal input or full history. A provider uses its own authorized access to read an existing decision, never to create one.

Send local name, channel, reference and subject: workflow and transition IDs, full item ID, owner, revision, pass position and lock digest. Bind the approval request to those exact fields. Require an exact subject, channel and reference echo, an affirmative decision, matching owner and a stable source decision ID. An Orca provider must check the actual owner's item answer to that request; a GitHub provider must check an approving review on the intended repository and revision with that request binding. A generic approval of a branch is insufficient. Neither may manufacture a match by echoing the caller's subject without consulting the source. Supply the interoperable contract and native fixtures for both channels, not a bundled account client. Teams supply the trusted connectors. Denial, missing or superseded answers, mismatches and transport errors leave the plan passed. Never log tokens or raw answers.

Run the prompt or lookup outside the lock and recheck the full snapshot, configuration and approval prerequisites before writing. A preview shows requirements and advice without asking or looking up a decision. Record the actual channel in the engine-owned event, `attested` assurance and a protected receipt with provider, subject and source reference (no external reference for terminal). Show it in both outputs. Replay checks the transition's allowed source and receipt, never calls a provider for old evidence. Keep existing `cli` and bootstrap accept events readable as legacy attestations, not relabeled approvals. No new accept may emit those legacy channels. Preserve ordinary CLI channels for unrelated events. A policy edit removing a historically required binding must retain replay compatibility or fail explicitly.

### [ci] Exercise a workflow with no software vocabulary

Keep a complete test-only publishing workflow and a separate patch in the test tree. Use a collection and entries with different prefixes, headings, metadata, statuses and verbs. For example, send a volume from composing through inspection to commissioned, then close it as shelved. Use declared pass locks, a differently named constant attestation field and an approval fixture for commissioning. Allow entries only after that grant. Let an entry go from queued to writing to printed, with a bounded return for corrections. Use the done role without a status named `done`. Include an ordinary writable action output named `assurance` where it is not the protected constant. Also prove that the actual renamed protected field cannot be written by an action.

After `mise run build-native`, drive the real executable outside the checkout with the fixture root, explicit provider grants and `--patch` on every applicable invocation. Show an observable difference without the patch on an isolated input, such as a return refused at the base limit and allowed by the patched limit. Create, edit, submit, return, resubmit, approve, create a child, discover and activate it, exercise correction, close child then parent, reopen in a fresh process for list, show and check. Assert persisted data, actor and evidence checks, guidance and the absence of default-only commands. No Dart-side shortcut to seed history or choose edges. Run as a required CI case on Windows, macOS and Linux, not a test of YAML spelling.

The current triggers are pushes to main, pull requests targeting main and manual dispatch. Give pull request runs a concurrency group unique to the run ID and disable cancellation for them. A shared group with cancellation disabled can still discard a pending run. Keep ref-based grouping and superseded-run cancellation for other pushes, isolated from pull request groups. Preserve dispatch behavior, permissions and the three-platform matrix. Check run identities and conclusions on a burst of three PR updates and supersession on main from Actions run records, not by reading workflow prose in a product test.

### [verification] Check outcomes and refusals

Use self-contained fixtures and shipped executable inputs only. Most cases use in-memory records, an injected comparison source, terminal and plugin host and one controlled clock per test. Count writes, calls and emitted changes. Exercise real Git objects, pipes, process exit, locking and the compiled CLI in a small integration set. Use one temporary directory per case, explicit absolute paths, working directories and environments. Wait for readiness, exit and handle closure before cleanup. No sleeps, timing assertions, global environment changes or retries of failed tests. Drive timeouts after the intended event. Reserve minutes only for an outer hang guard.

Run targeted mise tests locally. Run the full suite and all skill tests only on CI. Compare shipped resources, bundle entries and installed files against the workflow pins, not a hard-coded digest or the wording of instructions. Exercise the four installer targets, patch provenance, shared roots, recovery and discovery with isolated inputs. Do not read real plans, project prose or developer state in tests. Separately run `mise run cli -- check` on the unchanged existing store as a release check.

## Acceptance

- A new default story cannot finish directly, with live or all-dropped children, without a complete passing round, under a blocked ancestor or without matching successful CI evidence. Its live state prevents epic completion. Guidance identifies the next actor and actual command in both output modes.
- Format 1 work, both older plan formats, prior approvals and old custom workflows still replay without rewrites. Direct tasks stay usable. A workflow omitting review, skills and approval runs without Git, setup or a provider.
- Plan and task triage require every configured answer and its evidence. All no answers allow light detail. Each individual hit and each unsure answer require the full set. Missing full detail fails, including on an imported plan. Plan locks cover triage. A full task under a light plan can supply local detail. A diff raising light work to full requires the missing supplement without changing closed tasks.
- Both package and standalone CLI resolve shipped step skills and five distinct reviewer skills offline. Patches add and replace skills. Missing resources, bad pins and dangling bindings fail. Plain and JSON discovery name the right versions before and after a transition. A skill replacement cannot silently change an in-flight packet.
- CI installs the selected workflow for Claude, Codex, OMP and agy into the two shared project roots. Verify shipped and installed files by identity and digest, not wording. Preview and unchanged repeat write nothing. An upgrade, missing file and interrupted install recover safely. Links, local edits and unrelated skills are not overwritten.
- Missing or invalid task ratings fail. A simple low-risk story needs only correctness. Mixed ranks take the maximum. At 99, 100, 399 and 400 changed lines the respective size ranks are 1, 2, 2 and 3. A sensitive deletion or added plugin call raises a small change to 3. A later smaller diff cannot lower it.
- Patches add, remove and replace reviewers and change skill bindings and thresholds. Explicit and auto choices cannot remove a required role. Invalid attachments fail before writes. A later patch does not change an in-flight packet. History shows who ran each role, with which skill pin and why.
- Missing, extra, duplicate, stale and self-authored reports, blank scenarios, bad citations and an opposite verdict leave history untouched. A clean report is required from every selected role. An open blocker survives restart, an empty diff and handoff. New major findings on unchanged lines become advice; eligible critical ones still block.
- A third request is recorded and routes to handoff. The outgoing implementer cannot submit round four. Owner reassignment permits the replacement to do so. A third pass permits finish but not an unapproved fourth attempt. A patched limit and person-only exit work without changing Dart. Repeated reads and withdrawals never reset the count.
- Later packets omit unchanged source and compare against the last completed round. A record-only commit preserves eligibility. A changed code tree, stale pass, wrong tested commit, missing link, pending, cancelled or failed run prevents finish. A successful rerun on the same candidate suffices. Offline replay checks receipts without fetching Git objects or external decisions.
- Terminal approval still rejects piped answers, agents, wrong owners and stale confirmations. Configured Orca item and GitHub review fixture providers record distinct channels and decision references. A denied, ungranted, mismatched, stale or malformed answer never falls back to terminal or changes the record. Old plugins still work.
- A changed snapshot or configuration during an external call, a preview, a failed write or invalid replay evidence produces no partial change. No ordinary action can manufacture an approval or review receipt.
- The patched publishing cycle runs through the native executable on all three CI systems, exercises the changed rule, protects the renamed field and completes without default names. Three successive PR runs retain independent groups while superseded pushes to main still cancel.

## Open questions

None.

## Notes

None.
