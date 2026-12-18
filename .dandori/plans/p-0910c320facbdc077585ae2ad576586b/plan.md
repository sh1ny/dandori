---
format: 2
id: "p-0910c320facbdc077585ae2ad576586b"
kind: "plan"
status: "review"
summary: "Ship the default workflow as YAML. Let teams patch rules by ID, run bounded graphs and call named checks and actions from trusted executables without changing Dart."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T21:20:48Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T21:20:56Z"}
seal: {"metadata":"1555ff77a1229ae80615893ba688c119161cebf2593141348a294d7d78abfc9d","structure":"462327da38ec634e51d3706ccab06b25d47da952bb70401718634bde02715a4d","Why":"c718df40a2be5ca3951e20b4ab6c9650b5ab5224c730a7ff5a047888f5f7dabd","What":"e5bd35c8e47e84254035fb69a75730aae837cb26aa3121e024758d64a7b07b6f","Risk":"1420ed1a2aa0312b38820b1da691fc4a9f9e9fb0fe07fc2924a4862983a1f584","Plan":"c4a81b7a4d629508aa1d000c032fc48d0badb619fe9f1312f5873ebe17078a2a","Design":"a8185148d153c8798a0d72431eb97cfe373c0f477ceeb8250ca2c0fdcdcc1441","Acceptance":"3e3188fc9c6f92651274ec49b0e99e9852fbd6e8960ba8bf259414b5c0d771fc","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"f29364ee7e9240adef54073be4915b4506ab385ba687112c935b0a6b10155db1"}
---
# Workflows as YAML, with named actions, patches and external plugins

## Why

A team wants one extra check before review. Today it would have to change Dart or maintain a copy of the workflow. A writer who wants chapters instead of tasks has a harder problem: changing a heading alone does not change who can act, what the CLI suggests or what history replay permits.

Let the team patch one rule. Let the writer replace the whole workflow. Run both through the same engine that checks this plan.

## What

Ship the current workflow as YAML in the main dandori package. Describe the item tree, Markdown layouts and state graph in data. Let a command take one conditional edge, with named checks and actions supplied by the library or an explicitly trusted executable. Keep one plan file, including its design, history and review copies. Keep one file per child.

First fix the handoff problems seen while closing the first two plans. Then make the shipped workflow a client of the public API. Existing stores need no configuration, conversion or new evidence. A project can instead supply a complete workflow or an ordered set of changes to the default.

This does not add parallel paths, an unattended runner, an expression language, arbitrary document parsers, a plugin installer, persistent plugin processes, remote storage or a separate workflow package.

## Risk

Users: Local maintainers and their agents run commands in a checkout. Teams share rules in Git. Plugin authors supply checks and actions. Library clients may supply their own store.
Threats: Protect records against accidental rule changes, stale writers, malformed data, hung tools and invalid results. A checkout must not authorize an executable. Trust the selected workflow as policy and each approved binary as code running with the user's rights. No sandbox, identity proof, protection from deliberate rewrites or rollback of external side effects.
Scale: One local project, hundreds of items, dozens of steps and review rounds, a handful of layers and plugins. Process startup per call is acceptable. Starting a process per historical event is not.
Good enough: Invalid configuration explains what to fix before a record changes. A failed call cannot commit half a transition. A second workflow works without Dart changes. Both earlier plans and their children still check without edits. No throughput target or guarantee against a malicious local administrator.

## Plan

Astra submits this proposal through dandori. Opus 5.5 reviews the packet. Only the owner can accept a passing revision. Wait for acceptance before creating any work. Use the CLI for every record change and `next` to select work. Astra writes failing behavior tests before Gemini 4 Neon implements. Opus 5.5 reviews the code. If implementation review needs a fourth round, Astra takes over.

Make the CLI corrections the first story. Establish the compatibility cases before moving the tables. Load a small independent workflow and the shipped default through the same public path, then exercise ordered patches, graph decisions and process calls together. Cut over all entry points together so the codec and runner never disagree. Finish with a read-only check of the real store, separate from automated tests.

## Design

### [handoff] Close the right parent without another lookup

The current write result gives the child's ID, status and revision. Waiting parents appear only when `next` finds no ready task. After a successful transition closes the last live child, inspect the immediate parent in the resulting snapshot, even if another task is ready elsewhere. Return its ID, title, kind, current revision, responsible person, role, completion command and unmet prerequisite in plain text and JSON (`data.parent`). Use the same guidance for waiting parents in `next`. Do not change the parent. Say why completion is unavailable for a blocked parent or ancestor or all dropped children. Omit the hint for a root, a parent with live children, a failed write or a preview.

Use the transition's actor rule in `show`, `next`, parent hints and help. For an assignee show the effective person and optional `[--agent AGENT]`; distinguish the person acting directly from an agent acting for them. Mark owner-only commands as such, name the owner when known and say that `--agent` is forbidden. Do not offer the flag for direct-person actions either. Keep terminal confirmation distinct from owner-only completion. Include required evidence and the actual revision. Keep a runnable person command separate from explanatory text or optional syntax in JSON.

Add the stored opaque `revision` to each `list --json` item without changing ordering, filters or diagnostics. Plain `next` keeps the task, acceptance criteria, context and command but gives inherited design addresses in order, once each, with `show` instructions instead of block bodies. `show` and `next --json` keep the full blocks.

The store creates `.dandori/.gitignore` on create and replace if absent. This repository already ignores `/.dandori/.lock`. Stop generating an ignore file when writing an existing store. On first initialization only, skip generation if the root ignore file already has an exact `.dandori/.lock` or `/.dandori/.lock` line; otherwise keep the local `.lock` entry. This is a convenience, not a Git pattern evaluator. Never edit or remove an existing ignore file. Help already works without opening a store and the old tasks are closed; neither needs a new feature.

### [loading] Select one workflow for the whole command

With no project configuration use the package's `lib/workflows/default.yaml`. Bundle its exact UTF-8 bytes for standalone builds through a reproducible build step. Check byte equality in CI. Never locate it relative to the caller's working directory. Remove the hand-maintained Dart table. Expose the loaded `defaultWorkflow` as a cached final value, not a const. Update const defaults and callers together. Keep the existing convenience functions for the default. Document the loss of const use for library clients.

Expose the loader, immutable workflow model, registry and configured runner through `lib/dandori.dart`. Accept bytes, named sources, a registry and an injected process host. Let the caller construct the codec and store with that same resolved workflow. CLI discovery, help for a selected workflow, validation, replay, reads and writes use one compiled definition. The shipped YAML uses no private API. No branch in the engine on a default ID, command spelling, plan kind, review format or section title. Keep review reports, advice and packet generation in registered handlers. General help outside a store uses the shipped workflow and starts no plugin.

At the selected project root read optional `.dandori/workflow.yaml`. A complete `workflow` document replaces the base; a `patch` document starts from the shipped base. Apply repeated `--patch FILE` arguments afterwards in command-line order, resolving relative paths from the invocation directory. No directory scanning, includes, implicit home overlay, network fetch or environment interpolation. Missing explicit files, unreadable configuration and malformed layers are errors, never reasons to fall back. Keep configuration out of record discovery. Reject linked project configuration and use the store's path safeguards for record paths.

Load before opening a write transaction. Parse and validate document shapes, apply operations, validate the resulting graph and resolve registry contracts before evaluating records. Report source, line or selector, rule, cause and repair in plain and JSON diagnostics. Use exit 1 for invalid definitions, refused calls or bad data, 2 for CLI usage and 3 for storage I/O. `check` validates the effective workflow even with zero records. Validate the entire selected store against it before allowing a write. No implicit migration: removing a used status, field or historical edge requires restoring compatible rules or a separate migration. A patch changes policy for the whole invocation, not just future items. Keep shared rules in Git; local overrides are the caller's responsibility.

### [schema] Describe the document and its graph together

Use one UTF-8 YAML document per file. Define a strict subset at the token level before any implicit scalar conversion. Quoted scalars are strings. Plain `true`, `false`, `null` and canonical decimal integers have their JSON types; other plain scalars are strings. Thus `yes`, `012`, dates and `1.0` never become booleans, octal numbers, dates or floats. Quote `!name`. Require unique string keys, including after decoding escapes. Reject empty implicit values, tags, anchors, aliases, merges, directives, multiple documents, duplicate keys, unknown properties, wrong types and unsupported schema versions. Bound source size and nesting before building the model (1 MiB and 64 levels per file). Ship the versioned schema and use it at load time.

This fragment shows how a complete workflow connects the tables. It omits unrelated fields, states and terminal steps. `schema` versions the configuration; `format` versions records.

```yaml
schema: 1
type: workflow
id: publishing
kinds:
  - id: chapter
    prefix: c
    root: true
    children: []
    createFormat: 1
    formats:
      - id: chapter-v1
        format: 1
        initial: writing
        fields:
          - {id: audience, type: string, required: true}
        sections:
          - {id: story, name: Story, shape: prose}
          - {id: notes, name: Notes, shape: prose}
steps:
  - {id: writing, formatRef: chapter-v1, status: draft}
  - {id: checking, formatRef: chapter-v1, status: checking}
gates:
  - id: ready
    checks:
      - {id: length, name: editorial.longEnough, params: {minimum: 200}}
      - {id: clean, name: "!editorial.hasMarker", params: {marker: FIXME}}
transitions:
  - id: submit-chapter
    command: submit
    actor: author
    edges:
      - {id: send, from: writing, to: checking, gates: [ready]}
    triggers:
      - id: log-submit
        on: transition
        actions:
          - {id: stamp, name: editorial.stamp, params: {label: submitted}}
  - id: return-chapter
    command: return
    actor: reviewer
    edges:
      - {id: retry, from: checking, to: writing, loop: revisions}
loops:
  - {id: revisions, limit: 3}
```

Keep the fixed Markdown envelope, title, identity, tree links, status, history and seals. Declare the ordered metadata layout, summary constraints, owner and assignment rules, dependency and design permissions, child directories, edit and import permissions, lock inputs, channels, evidence fields and CLI bindings in YAML. Formats select ordered section names and existing shapes, including required labels. Extra user metadata is an ordered set of string, integer or boolean fields supplied at creation with repeated `--field KEY=JSON`, sealed and immutable thereafter. Reject duplicates, reserved keys, missing required values and wrong types. Expose values in `show` and to checks. Evidence is separate: declare its type, input option or producing action, required transitions and replay rules. Keep one structured file input per command and forbid it with interactive confirmation.

Require one root kind, distinct one-letter prefixes and safe unique child directories. Use the existing root plan path for every root kind; do not derive paths from arbitrary strings. Validate parent kinds, creation formats, status roles, section references, command collisions and permitted writes across all versions. Create default plans at format 2, read plans at 1 and 2, keep work at 1. Preserve bootstrap events, history spelling, ordered fields, locks, seals, design addresses and review snapshots. Do not rewrite an old record to load the graph.

### [graph] Take one edge per successful command

A step is a waiting state, unique by kind, format and status. Creation enters its initial step. Mark terminal steps explicitly. A transition binds one CLI verb and actor to ordered edges. For a given source and verb require one transition. Edges stay within one format. Evaluate matching edges in declaration order against the same snapshot and proposed input. Take the first whose gates all hold. An unconditional fallback must be last. If none matches, explain the unmet gates and do not write. An evaluation error stops selection; it is not a false result. Require distinct destinations for alternatives from the same source and verb so `action` and `to` identify the edge on replay. Expand restoration after a block to the possible return edges and require the target to be the actual pre-block state, ignoring intervening edits.

Validate reachability from legal initial states, reject outgoing edges from terminal steps and reject dangling references. A loop names a positive integer limit. Each marked edge consumes one return from that loop's budget per item, shared across its marked edges. Removing all marked edges must leave an acyclic graph, including self-edges and restoration paths. Reject unused loops. A limit of three allows the initial visit plus three returns. Derive counts from committed history, not time or process memory. Count every marked crossing, never reset on exit, edit, withdrawal or restart. Refuse an exhausted selected edge without falling through to a different outcome. Show the loop, count and limit. Other exits remain available. No automatic pass, finish or approval. Edits, imports and read steps do not traverse the graph.

For both default plan formats mark returns to draft from request, withdrawal and revision. For work mark returns from blocked. Give each family a generous explicit budget of 100 returns per item. These guardrails are not the review packet's round number or the repository's three-round code review rule. A maintainer can raise a limit by patch. Preserve a legal exit such as drop. Replay rejects an over-budget history under the selected rules.

Use the same decision logic for execution and guidance. `next` uses the declared activation and completion roles, not task or finish literals. Evaluate snapshot-only readiness checks on demand; indicate missing input or confirmation rather than running actions or prompting on reads. A failing tool is an error, not evidence that no work is ready.

### [registry] Keep decisions separate from effects

Extend `CheckRegistry` and `validateWorkflow` rather than adding a second dispatcher. Register checks, actions and read steps with unique names, allowed phases, parameter contracts and result contracts. Resolve every reference, including unreachable handler bindings, before use. Reject duplicate registrations, wrong roles, unsupported phases, undeclared output targets and missing, extra or mistyped parameters. Core and external implementations use the same invocation types. A registry adapter handles process I/O; the graph runner does not inspect the provider.

A gate is an ordered list of checks. AND lists short-circuit on false. A single leading `!` negates a boolean only. No `any`, expressions, string substitution or script fragments. A check gets read-only input and returns a boolean with an optional explanation or an error. Keep actor, revision, terminal, lock, graph integrity and evidence enforcement outside negatable predicates. A workflow may omit review entirely. It cannot manufacture a terminal attestation or change the actor of an event.

After authorization, evidence input checks, edge selection and budget checks, fire source `leave`, transition `transition`, then destination `enter`. Creation fires only `enter`. Run triggers and their actions in list order. Give each action the original snapshot, selected edge, validated inputs and earlier staged outputs. Changes cannot affect branch selection. Declare writable evidence and section IDs per binding within the transition's allowed set (creation uses its own declarations). Reject conflicting writes, locked sections, unknown fields and attempts to set status, identity, history, seals, locks or confirmation. Validate section shape and evidence, apply lock effects, replay and check the whole candidate before one conditional create or replace. Failure discards everything staged. Dry runs evaluate the same calls without committing. No post-commit hooks or automatic retries.

Retain deterministic in-process replay and snapshot invariants, prompt augmentation and read handlers. Register structured review preparation as an action and its historical validation separately. Live-only predicates, including external checks, attest a decision at write time. Do not try to reproduce historical sibling states or rerun external code on replay. Check the source, action, destination, actor, evidence, budget and all declared replay invariants from history. Reject live-only handlers in replay or invariant slots. `check` may describe providers but never runs their transition actions or live predicates.

### [patches] Change one named element at a time

Give each step, transition, edge, loop, gate, check reference, kind, format, section, field, trigger and action binding a stable ID independent of display text and position. Use lowercase ASCII words and digits separated by hyphens, beginning with a letter. IDs are unique in their containing list; cross-referenced format IDs are unique across kinds. Handler names are separate from binding IDs. Keep shipped IDs stable across compatible releases.

```yaml
schema: 1
type: patch
operations:
  - {op: set, path: "loops[id=plan-returns].limit", value: 120}
  - op: append
    path: "steps[id=plan-review].triggers"
    value:
      id: record-entry
      on: enter
      actions:
        - {id: record, name: editorial.stamp, params: {label: review}}
  - {op: remove, path: "steps[id=plan-review].triggers[id=record-entry]"}
```

Paths start at the workflow root. Follow literal schema keys separated by dots. Select a list member only with `[id=literal]`. No index, wildcard, recursive descent or code. Require exactly one target. `append` adds one new member to a declared list, `remove` deletes a selected member and `set` replaces an existing scalar with one of its declared type. Materialize omitted optional lists as empty. Never set an ID, document type or schema version. Reject duplicate IDs immediately. Apply operations in order to a private copy; later operations see earlier edits and the last valid scalar set wins. Check references and handler bindings on the final result so a layer can remove a rule and its uses together. Any failure discards the entire composition. Identify the layer and operation in diagnostics. Never write the merged workflow back.

### [plugins] Start only code the caller chose

A workflow can require a provider ID, never supply a command line. The caller grants permission per invocation with repeated `--plugin ID=ABSOLUTE_PATH` or an explicit library mapping. Start only required, mapped providers, once each for `describe` in declaration order. Reject missing grants, duplicate IDs and invalid paths. No PATH search, shell, project auto-discovery, downloaded code or executable selection by a patch. An approved provider can receive project data even from a patched workflow. Inspect both before granting access. Use an explicit working directory outside the checkout and a minimal platform environment without inherited tokens. This limits accidental disclosure; it does not restrict filesystem or network access.

For each describe, check or action start a fresh executable directly. Set `DANDORI_PLUGIN=dandori-v1`. Before sending any record data require the first stdout line to be `{"magic":"dandori","protocol":1}`. This catches the wrong program, not an attacker. Send one UTF-8 JSON object followed by LF on stdin and close it. Read one JSON result line, EOF and exit zero. Accept CRLF framing. Drain stderr concurrently, keep it separate from protocol and CLI stdout, escape control characters and never echo request bodies in diagnostics.

```json
{"method":"describe"}
{"ok":true,"result":{"id":"editorial","checks":[{"name":"longEnough","params":{"minimum":{"type":"integer","required":true}}}],"actions":[{"name":"stamp","params":{"label":{"type":"string","required":true}},"outputs":{"evidence":["stamp"],"sections":[]}}]}}
```

The two lines above are request and reply, not a transcript of the handshake. Prefix local names with the provider ID and a dot. Parameter maps are closed objects of string, integer and boolean properties with explicit required flags. Use the same rules for core calls. A `check` or `action` request adds `name` (local), `params` and `context` to `method`. Context includes the current item fields and sections, revision, proposed command, actor, source and destination, input evidence, staged changes and preview flag. Use null for absent values, including the revision on creation. Omit history, process environment, unrelated records and terminal input. Checks return `{"ok":true,"result":{"value":false,"reason":"Too short"}}`. Actions return `{"ok":true,"result":{"evidence":{"stamp":"submitted"},"sections":{}}}`. Accept only declared output subsets validated against the workflow. `{"ok":false,"error":"reason"}` fails the call, never a negatable false. Reject duplicate keys, extra output, malformed UTF-8, unknown fields, wrong provider, version, result or exit status.

Use one deadline per call from launch through exit and pipe closure, including handshake and describe (10 seconds by default). Bound request and stdout to 1 MiB each and stderr to 64 KiB. On timeout, overflow or protocol failure stop input, kill a running child, reap it and close the host's pipe handles before returning. Do not wait indefinitely for inherited pipe ends; spawning descendants is unsupported. Report provider, method and failure stage. Do not retry. Plugins must be side-effect free, including on preview. The protocol provides no write operation. A binary running as the user can ignore that contract; neither the magic value nor a timeout prevents it.

Describe before taking the store lock. For live calls capture an immutable snapshot, release the lock, evaluate, then reacquire and compare the complete ordered set of IDs and revisions and effective configuration sources before writing. Reject changed inputs, new diagnostics or a stale target without rerunning the plugin. Apply the same fresh checks after any terminal prompt. Never let a plugin supply the answer. Preserve the existing single-file atomic replacement and lock contention behavior.

### [verification] Prove that the default is optional

Use self-contained records and shipped runtime inputs only in tests. Exercise a chapter workflow with different fields, states and headings, no review command and no children, then a nested tree with branches and repeated returns. Compare the package and standalone defaults from outside the source checkout. Test mixed record formats, actor restrictions, review packets, advice, locks and replay with invented fixtures. The real store check is a manual release step, never a test dependency.

Use the in-memory store, injected terminal and one controlled clock per test. Count calls and writes. Keep a small set of real process, pipe, file and lock cases on Windows, macOS and Linux. Use absolute paths, explicit environments and working directories, one temporary directory per case and no global changes. Synchronize on readiness and exit events. Trigger timeouts after the intended handshake or request, not by sleeping. Await child exit and handle closure before cleanup. Real time is only a generous outer hang guard in minutes. Never retry a failed test. Run one targeted mise test locally; the full matrix runs only on CI.

## Acceptance

- Closing the last live child reports the correct parent, actor, revision, evidence command and any prerequisite even when another task is ready. A remaining live sibling, preview or refusal produces no completion hint. No parent closes automatically.
- `next`, `show`, help and parent guidance distinguish agents from owner-only or direct-person actions. JSON list revisions work for conditional writes. Plain next gives ordered design addresses without bodies; show and JSON next retain the full context.
- Writing an existing store does not add or change an ignore file. A new store honors the specified root lock entries and otherwise gets a local lock exclusion.
- The package and standalone CLI load the same shipped YAML outside the checkout. With no overrides, `dandori check` passes on both earlier plans and all their children unchanged. Format 2 review, format 1 replay, typed owner acceptance, locks and stale-write refusals still work.
- A replacement chapter workflow can create, show, change state and replay a custom field and layout through the public API and CLI without a Dart edit. It has no review command. The engine does not depend on default names.
- Strict loading preserves string-like dates, yes and leading zeros. Invalid types, duplicate keys or IDs, tags, aliases, unknown fields, unsafe paths, unresolved references, name collisions, wrong phases and invalid parameters fail with a located diagnostic before any record write, including in an empty store.
- Project and command-line layers apply in the specified order. Append, set and remove affect only their named targets. A stale selector, wrong target type or dangling final reference fails the entire load without modifying the base.
- A sequence, overlapping conditions, fallback, no match, negation and a check error choose the specified edge or refuse. An unbounded cycle, including a self-loop or restoration path, fails to load. A limit of three permits three committed returns across restarts, refuses a fourth and leaves other exits available.
- Trigger order and staged data are observable. A denied gate, conflicting edit, locked target, invalid evidence, later action failure, stale snapshot, dry run or storage failure leaves no partial record change. Replay never invokes a plugin for an old event.
- A checkout alone cannot launch code. An approved executable can describe and supply a check and an action through the same registry as core handlers. Unknown names, invalid schemas, wrong handshakes, malformed or oversized output, nonzero exit and hangs at handshake or reply fail closed. The host reaps the child and releases handles without holding the store lock across a call.

## Open questions

None.

## Notes

The owner chose YAML, one plan file, named calls, ID patches and external executables on 18 December 2026. The default stays in the main package. The process protocol borrows the launch and handshake pattern, not wire compatibility with HashiCorp go-plugin. The limits, file names and command options above are proposed defaults.
