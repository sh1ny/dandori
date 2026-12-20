---
format: 3
id: "p-825ef79f119e8328158b71508eaf66a2"
kind: "plan"
status: "review"
summary: "Give agents a workflow-driven briefing, a saved person and a safe route into Dandori through setup, Claude session context and people-first guides."
owner: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T12:46:25Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T12:46:32Z"}
seal: {"metadata":"fd48b64ebb754cbfb944ef736b81911758f6cfba5c8db9fc6b34ad1c94e9ebd1","structure":"155a500f2bc133a283e6ea2ec53eccb7043f14a6921b07b5f18d984a877bef7b","Why":"c6b0462252c83825a4b44a4a14e464c699191ca3474755f44bda39161fd6ff30","What":"655427bda7988626dcd69d798f2e272c1867d7af05c8f5c2da63e9c231be69a7","Risk":"622103b489d4de4e79fa6e28428f5e86d6e92ac020de2595d47f4044b514cef6","Plan":"dfc5b84dd91ad7f45453da4d9edd623b57046edafb3d9a1ff9485b209e762a6c","Design":"0f277f43d322ec968e411319d2d44a56cfcebf702899e1b6e95e2923bd1f8eb5","Acceptance":"acd849287806ddba0e601829df392dffb4497f2876e94943e2e1b55359a6545f","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"d46a3735a9c03f7c06d9f4ddde182619fcde98a195c9e4573d70613884b42008"}
---
# Dandori explains itself to agents

## Why

A person asks “What's next?” in a fresh session. With one plan awaiting review and no tasks, `next` has nothing to offer. The agent would have to know to list plans, inspect each one, ask whose name to use and distinguish a reviewer’s job from an owner’s decision. Even with the step skills installed, nothing tells it to do that. “I accept” is especially easy to get wrong: the person needs a handoff, not an agent typing a confirmation.

## What

Give every agent one starting point, `dandori prime`. Explain the rules, identify the person the agent represents or ask, and show all live work with its next step and skill. Keep the task picker separate. Ship one entry skill, a managed project instruction and, for Claude Code, automatic session context. Let a person save their name once outside the repository. Ship the people-first guide with the feature.

Do not change who may act, what a review proves, which tasks are ready, how records are stored, or how the host launches reviewers. No new tracker, project initializer, slash commands, automatic transitions or edits to a person's shell profile.

## Risk

Users: People sharing a checkout or switching projects, agents with and without skill support, independent reviewers, and maintainers of custom workflows on Windows, macOS and Linux.
Threats: A misleading instruction can turn a suggestion into an unauthorized write. Project data can contain instructions or shell syntax. A stale preference can name the wrong person. Setup can overwrite handwritten instructions or executable hooks, follow a link, or stop halfway through an upgrade.
Scale: One local project, hundreds of records including closed history, four setup targets sharing two skill roots, one instruction file, one Claude settings file and one small preference per OS account. Session context is scarce even when the store fits in memory.
Good enough: No inferred consent, automatic project code execution, lost unrelated bytes in instructions, lost user settings or silent partial success. Every live item in a valid store is discoverable, including waiting work. Refuse ambiguous ownership and detected conflicts. Trust the installed CLI, normal PATH, OS account and local filesystem; not a sandbox against a hostile account, forged receipts or a writer racing the final rename. No promise a particular model will select a skill or obey a prompt.

## Plan

Submit the proposal for independent review. Only the owner accepts the passing revision. No breakdown, test locks or implementation before acceptance. Afterwards define observable cases before implementation, review the breakdown and fixtures before locking, and use the normal task, code-review and CI closure flow. Integrate the read path before wiring automatic startup. Release the command, setup, skill bundle and guides together.

## Design

### [triage] Where a mistake travels

components: yes | lib/src/discovery.dart:442 | CLI discovery, setup, workflow skills and the session hook must give the same handoff.
state: yes | lib/src/setup.dart:958 | Existing skill receipts cannot identify the project instruction, hook or a user's preference.
concurrency: yes | lib/src/setup.dart:489 | Two setup calls or an editor can change a destination between inspection and publication.
boundary: yes | lib/src/cli.dart:78 | Setup crosses into project instructions and Claude settings; startup feeds output to another program.
volume: yes | lib/src/discovery.dart:344 | Repeating full show payloads copies siblings and design bodies for every item on every session start.
harm: yes | lib/src/integrity.dart:1077 | An agent could mistake a stored owner name for permission to accept or approve a replacement test.

### [context] What exists at 509bf9f

`runCli` discovers an ancestor store and handles setup before dispatch to the configured runner. `next` selects tasks. `show` builds a rich handoff, but `computeNextGuidanceDetails` returns formatted text and a direct-person command even for the first blocked suggestion. Its read hint requires a code submission. The default plan review has a read step too, and its suggested transition is a pass, not an instruction to pass. A passed plan has no bound skill. An accepted empty plan has a breakdown skill but its suggested finish fails the child check.

Setup composes the active layers, checks pins, deduplicates skill roots and journals publication. It has no uninstall operation. Claude and omp share `.claude/skills`; codex and agy share `.agents/skills`. The destination alone cannot tell whether Claude integration was requested. Existing projects may have only old skill receipts, hand-written instructions, or no store yet.

### [decisions] One briefing, never an authorization

Make `prime [--person NAME] [--json]` a native read command alongside host-managed setup. Reserve the name against special actions, transitions and workflow reads in validation, including setup compilation. Reject collisions explicitly rather than shadowing a custom write. Advertise prime and setup in global help and extend setup help. Keep `next`, `show`, existing write arguments, review packets and record formats compatible. Add `prime --session` for compact plain context only. Reject incompatible or unknown options, duplicate singletons and positionals as usage errors.

Use the stored name only as the default in the briefing. Agents pass the resolved name and their own explicit agent ID on delegated writes. A direct write without `--person` still fails. This avoids silently turning an unattended command into a direct-person operation. Do not select a person from Git, environment login, project files, an item's owner or the first assignee.

### [modules] Decisions behind small interfaces

`lib/src/cli.dart` routes prime after host flag extraction, using the existing root, layer, diagnostic and stream adapters. In `lib/src/prime.dart`, one operation takes the configured codec and registry, store, resolved identity and display mode and returns a Result. Use `loadDiskWorkflow` once, not a second composition path. Take one `Store.locked` snapshot and use `analyzeGraph` with snapshot diagnostics and the configured registry. Project from the resulting graph, not by running list and show subprocesses. No new store or approval interface. Native CLI fixtures cover dispatch, in-memory graphs cover projection.

In `lib/src/discovery.dart` extract the structured choice behind `computeNextGuidanceDetails` before formatting. Keep candidate ordering, loop accounting, gate inspection, role and evidence lookup there. Show keeps its existing renderer; prime consumes the choice, step binding and active reads, never parses human text. Tests cross both outputs with the same workflow. The preference reader/writer takes an injected user directory and returns a validated name, absence or diagnostic; the CLI alone knows the platform paths. Tests supply isolated directories.

`lib/src/setup.dart` owns one preflight, preview, publication and recovery decision. Private document transforms take existing bytes, managed fingerprints and desired version or removal, and return unchanged, replacement, deletion or a conflict. They know marker and JSON structure; they never perform I/O. Use the same planned changes for dry run and apply. Exercise the public setup operation with fixture projects and injected publication stops, not tests of private helpers. No separate installer for each harness.

### [interactions] From a question to a safe next step

Normal prime returns the usual `ok`, `data`, `errors` envelope in JSON. Data contains `store` (absent or present), `person` (name or null), `personSource` (explicit, saved or ask), stable `rules` IDs and `agent`, `personOnly`, `waiting` arrays. Keep tree order within each. Include each live ID once by resolved format and `isLive`, not by a list of status names. Rows carry full id, revision, kind, status, title, nullable skill (id, version, install hint as in show) and `next` with mode, command name, argument vector, actor role, required person/agent when fixed, terminal requirement, missing inputs and diagnostic codes. Missing commands and skills are explicit nulls. Distinguish a read, delegated template, human handoff and unmet prerequisite. Plain output renders the same decisions with Next and Skill, not a second policy.

Always explain Dandori's purpose and the fixed rules: use the CLI for every record change, pass bodies by file or stdin, never edit records or seals, identify delegated writes, follow the current skill and checks, seek independent review, stop and report refusals, never perform or confirm a person-only action. Derive the list of restricted actions from the effective workflow, including non-suggested actions and imports. Keep restrictions per kind, state and role when a command is shared. Never treat a read as approval. A revision is a snapshot, not a reservation: refresh after changes and let the write recheck everything.

Choose the next step in this order:

- Prefer applicable workflow read steps for the current format and state. Resolve the read command and options from the tables. For a proposal in review, send an independent reviewer to the packet with `--json`; for code review include required role choices from the submission. Do not recommend a verdict before reading or treat the submitting actor as their own reviewer. If several reads apply, list alternatives in declaration order. The read belongs in agent, even when the eventual decision belongs to a person.
- Otherwise consider suggested outgoing transitions in workflow order, respecting loop limits and snapshot prerequisites. Use the first viable one, not the first command string. If completion alone is blocked for lack of children and the format permits child creation now, point to breakdown with the workflow create action, parent ID and permitted child kinds, not owner finish. Never suggest creating missing generated release children. If children are still live, point to them. A blocked status with a valid unblock step can have a next action; a blocked check is not a runnable step.
- Derive delegation from `actorRoleAllowsAgent`, `checkActorRole`, replayed creator pair, effective assignee/owner and registry terminal/approval requirements. Author is not synonymous with creator. For creator require the exact pair, including a null agent; for author-or-owner preserve the creator route and direct owner alternative. Never suggest changing agent identity to impersonate another actor. Put direct-only and interactive decisions in personOnly even if the saved name matches. For a different assignee or fixed agent, show the required actor and hand off, not a write as them. Unknown identity leaves reads available and delegated writes waiting for a name. Distinguish waiting for another delegate from a non-delegable decision.
- Inspect applicable edge guards, not just transition-level checks. Where multiple edges, negation, external checks or missing inputs prevent proving a route, give conditional guidance, not a claim of readiness. Never offer an agent write if a possible route requires a person. Keep missing evidence as typed slots from CLI field metadata; never invent report contents, protected outputs or confirmations. If no usable suggestion remains, keep the item in waiting with the first unmet rule or no-suggestion reason and a show lookup. `next` remains the way to select ready tasks.

For a passed default plan, show the owner how to inspect `approval-request ID` and run `dandori accept ID --person OWNER --revision REV` in their terminal. No confirmation text, no `--agent`, no invocation by the agent. Treat `approve-test` as restricted even though it is not suggested. Respect configured approval channels without granting one or claiming every workflow uses a TTY. Agent templates include `--person` and a required `--agent` slot. Display safe tokens literally; for unsafe values use labeled data and separate arguments, never interpolate values into executable shell text.

### [state] A name belongs to the user

Use standalone `dandori setup --default-person NAME` to set or replace, `setup --clear-person` to remove. Support `--dry-run` and `--json`; mutually exclusive with each other, agent installation, uninstall and project options. Handle before project discovery or workflow loading. Require an explicit choice from the person, never set on first read or ordinary setup. Show the account-wide scope and destination in preview. Plain `prime --person NAME` overrides for this invocation only. Changing projects does not change the default; show the source each time.

Use a single UTF-8 JSON object with version 1 and person in `dandori/person.json` under Windows APPDATA, otherwise absolute XDG_CONFIG_HOME or HOME/.config. No relative or project fallback. Require a nonblank single-line name without control characters or surrounding whitespace, at most 240 Unicode scalars. Validate explicit and saved values alike. Missing file means ask. Missing config home means ask with a warning and refuse preference writes. Refuse links, malformed, duplicate or unknown fields and unsupported versions; diagnose instead of guessing. Explicit override bypasses a broken preference. Never overwrite unknown data. Write via private same-directory temporary file and atomic replacement, no-op for identical state or clearing absence. Never place identity in project setup files, pins or hooks. Uninstall leaves the user preference alone.

### [installation] One entry and two project integrations

Ship `lib/workflows/skills/dandori/SKILL.md`, named `dandori`, pinned and bundled with the default workflow like its peers, not substituted for any step skill. Its description covers dandori, planning, what's next and review. Route through prime, ask for a missing name, inspect show and the indicated skill, use next for task selection and hand decisions to the person. A custom workflow gets its own effective skills only. The project pointer works without skills.

Every successful target installation manages one root `AGENTS.md` block between standalone `<!-- dandori:begin -->` and `<!-- dandori:end -->` lines. Keep it short: call prime, follow its rules and step skill, leave personal decisions to the person. On first install insert after a UTF-8 BOM if present, before existing content, using the first line ending or LF. Own the block through its closing line terminator. This needs no change to a final unterminated user line. Update exactly that span in place even if moved intact. Preserve every other byte, including mixed endings, BOM and user text added later. Reject invalid UTF-8, partial, reversed, repeated, nested, unowned or locally edited markers/blocks. Remove only the owned span; delete the file only if created by setup and nothing else remains.

Only an explicit `--agent claude` installs a synchronous command group under `hooks.SessionStart` in project `.claude/settings.json`, with no matcher and one command hook running literal `dandori prime --session`. Claude supplies plain stdout as context on startup, resume, clear and compaction. No shell wrappers, data substitutions, workflow-supplied commands, plugin grants or changes to trust settings. Explain PATH and project trust requirements before installation. Never execute the hook during setup. An omp-only install never adds it or removes one previously installed for Claude.

Parse strict JSON with duplicate-key detection. Create missing containers, append one group, preserve every other key, value and array order including other SessionStart groups. Preserve unrelated numeric values without rounding; splice the owned JSON ranges rather than round-tripping unrelated data. Refuse malformed shapes, an equivalent unowned command, duplicate or edited managed groups. On removal delete only the matching group and now-empty containers created by setup. Leave pre-existing empty containers and unrelated hooks alone. Delete a setup-created file only if no user data remains.

### [publication] Ownership, preview and recovery

Add `setup --uninstall` for the whole project, without target arguments. Preview and remove all receipt-owned skill files and companions across both roots, the block and the Claude group. Use installed receipts, not today's workflow list; allow removal after a workflow disappears or breaks. Do not remove untracked skills or directories with other contents. Repeating a completed uninstall does nothing. Old skill receipts remain valid and do not imply ownership of a block or hook. Validate receipt IDs and filenames against safe single-segment rules before looking them up; never accept arbitrary paths from metadata.

Keep a versioned project receipt `.dandori-setup.json` for the managed block and optional hook, their installed fingerprints, created-file/container flags and participating roots. No copies of user contents. Match the block by its bytes and the hook by its full parsed group, not position or command substring. Missing expected content or corrupt ownership is a conflict outside recovery. Do not adopt unreceipted markers. Keep normal target installs additive across roots. Update an already managed hook on Claude upgrade only. A no-op changes no files.

Extend the existing setup journal rather than relying on cross-file atomicity. Serialize publishers per project with an OS lock independent of the store, including before the first record. Preview creates no lock file, directories, journal or preferences. Report target roots, managed file paths, exact proposed block and hook, create/update/remove/unchanged operations and conflicts in plain and JSON; never print unrelated settings. Preflight every affected destination, companion, receipt, staging path and ancestor before publishing. Reject links, junctions, unsafe aliases, wrong types, local edits and unreadable inputs. Do not recursively erase staging or user directories. Check original bytes or absence again just before each atomic same-directory replacement or removal; on a mismatch stop without overwriting the new content.

Persist operation, affected fixed targets, old and desired ownership and before/after digests before publishing; publish managed files before their receipts, clear journal last. Preserve recovery of legacy pending skill roots. An identical rerun accepts only recorded before or after states, completes outstanding operations and reports what it recovered. Refuse a different operation, changed source pins or a third file state with paths and repair guidance; do not blindly roll back over user edits. A crash may leave visible partial results, never a success report. No store initialization by setup.

### [limits] Startup is a read, not a repair

Use normal explicit root or nearest store. Without a store return success with rules, identity, empty groups and first-create guidance using `--root` and the effective root kinds. An existing empty store is distinct. Never initialize on read. Do not mistake malformed configuration, invalid records, a locked store or an unreadable root for absence. Preserve usage 2, validation 1 and I/O 3 and structured diagnostics. Do not issue speculative commands for invalid data. Use existing store locking only; no create, replace, recovery writes, terminal calls, Git comparisons, external checks or actions. Normal explicit plugin grants may describe providers as during workflow loading. Automatic startup supplies none; a missing required grant fails visibly, not a fallback to default policy.

Full prime lists all live items without bodies, history, reports, diffs or sibling expansions. Compact mode takes no patch, plugin or identity arguments. Cap stdout at 8 KiB UTF-8, reserve space for rules, identity source, counts per group and a pointer to full prime. Include representative complete rows from each nonempty group before more of any one, with explicit omitted counts. Use compact IDs and fixed labels if values are too long. Do not stream partial commands. Omit free-form project prose including titles from automatic context; treat names and workflow tokens as quoted data, escape controls and terminal sequences. Invalid startup emits only a short diagnostic code and manual lookup on stderr, not file contents. A hook failure must not launch a repair or prevent manual use.

Keep setup document inputs bounded: 1 MiB each for instructions and settings, 4 KiB for the preference, JSON depth at most 64. Check proposed sizes too. Reject excess before publication. Keep the existing workflow, resource and store limits. One graph analysis per briefing and one projection over ordered IDs, not a per-item scan of the store.

### [guides] What a person says and decides

Rewrite README and the docs entry, install, first-run, usage and recipe paths around phrases, what comes back and what the person decides. Show how to bootstrap before any skill exists, preview project changes, choose a name, plan or make a quick change, ask what's next, request independent review, inspect advice, accept at a terminal, break down, work, interpret CI and stop for the day. Distinguish building Dandori from configuring a project. Explain upgrades, conflicts, uninstall, changing the saved name and disabling automatic context by removing the managed installation and reinstalling without Claude. Correct the quick-change roadmap and keep the command reference accurate. Link a separate `docs/for-agents.md` to prime, the shipped entry skill and command reference rather than copying workflow rules. Put executable examples in shipped resources, not prose-only fixtures.

### [verification] Observe decisions and installed files

Use self-contained test-tree records and workflows, shipped executable resources and CLI JSON. Exercise mixed roots, older formats, renamed steps, role changes, non-suggested actions, loops, alternatives and custom skills. Count snapshot loads and writes. Compare structured outcomes, not sentences. Drive setup on fixture bytes, including pre-existing hooks, byte-exact instruction surroundings, legacy receipts, malformed documents, concurrent edits and stops between publication stages. Verify installed pins and hook structure, and invoke its fixed argv against a fixture. Skill behavior evaluations run only in CI. Never read real plans, project instructions, README, docs or roadmap in tests, or match skill or help prose. Review the guide manually with a fresh-project walkthrough.

Prefer in-memory tests. For OS coverage use one unique temporary directory per test, absolute paths and explicit child cwd and environment. Use one injected clock, event barriers for competing writers and interruptions, and await exits and handle closure before cleanup. No sleeps, timing gates, shared process state or retries. Use only a generous outer hang guard. Run targeted suites locally and full CI on Windows, Linux and macOS.

## Acceptance

- A fresh project can be briefed before creation without writes. A valid mixed store yields every live item once, including a review packet, a passed plan requiring its owner, an accepted plan needing breakdown, a waiting parent and an assigned task. Closed items are absent. `next` still selects tasks and existing show handoffs remain compatible.
- Renamed actions, read steps, terminal guards, changed roles, exhausted loops, blocked dependencies, missing bindings and a different creator pair change guidance according to the effective workflow. No inferred verdict, forged actor or suggested blocked write. Invalid stores and command collisions fail explicitly.
- Setting, overriding and clearing a default works across sessions and projects without changing repository identity. Invalid preferences cannot silently select an actor. A matching saved owner still cannot delegate accept or approve-test, omit required identity or pipe confirmation. No read consumes a prompt or records an event.
- Setup installs the pinned default entry skill on all targets and only effective skills for custom workflows. Dry runs disclose changes without writes. Repeated and shared-root installs produce one block and only explicit Claude setup adds one working SessionStart hook. Upgrades preserve unrelated content. The compact briefing fits its byte budget and reports omissions; full JSON remains complete.
- Project uninstall removes only owned artifacts, including companions, preserving user files, settings and the saved name. Unsafe paths, ambiguous markers, altered hooks, local edits and over-limit inputs are refused. Preflight conflicts publish nothing. Interrupted publication resumes from verified states without duplicating integrations or losing edits.
- A person following the release guide can start from an unconfigured project, ask for work, distinguish review from acceptance, make the terminal decision themselves and remove setup. A fresh agent has a separate route to the live briefing and indicated skill without needing the development checkout.

## Open questions

None.

## Notes

Owner decision 580 follows the companion-pin and composition changes. Coordinate with guarded commit on its read-only snapshot and pending-release diagnostics: never trigger repair from prime, suppress affected subtrees and keep unrelated valid work visible when the store distinguishes them. Coordinate with review semantics on the authoritative packet and actor requirements; consume those results without recalculating verdicts, comparison scope or test grants. Neither plan needs to implement prime. Keep dispatch in the native host; if global help still lives in engine.dart, supply the host command descriptions at the host help call sites without changing the parallel writer.
