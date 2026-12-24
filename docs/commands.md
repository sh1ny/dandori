# Command reference

[Docs](index.md)

Use `dandori [host options] COMMAND [arguments]`. Replace uppercase placeholders with values. Brackets mean optional. The examples below use the [default workflow](default-workflow.md). It supplies `create`, `import`, review packet names and all transitions. A [custom workflow](custom-workflows.md) can change or omit them. Read `dandori --help` in the project for its names and roles.

## Host options

| Option | Use |
| --- | --- |
| `--help` or `-h` | Show help without writing. Outside a project, plain help describes the default workflow. |
| `--root DIR` | Select the project directory, not its `.dandori` subdirectory. Otherwise Dandori looks upward from the current directory. Use an explicit root for the first record. |
| `--patch FILE` | Apply an additional [patch](workflow-reference.md#patches). Repeat in order. Relative paths start at the working directory, even with `--root`. |
| `--plugin ID=PATH` | Grant a declared [provider](workflow-reference.md#providers) an absolute executable path for this invocation. Repeat for distinct providers. Do not grant untrusted code, even for previews. |
| `--json` | Request machine-readable results for commands. Help is text. |
| `--dry-run` | Preview a write or skill setup without saving it. Do not add to read commands. Previewing acceptance does not confirm it. |

## Options shared by write commands

- `--person NAME` identifies the person responsible. Add `--agent NAME` when an agent acts for them. Owner and direct-person actions forbid an agent. `setup` uses `--agent` for a different purpose.
- `--revision REV` takes the current revision from [show](#show). Required for `replace` and every transition, not `create` or `import`. A successful write changes the revision. [Recover from stale input](recipes.md#recover-from-a-stale-revision) before retrying.
- `--text-file FILE` reads UTF-8. Use `-` for stdin. Supply a Markdown body for creation, section content for replacement or a JSON object where a report is required. Do not include generated front matter.
- `--reason TEXT` records a nonblank explanation or evidence on commands that ask for one. `--review REF` identifies a passing plan review.

For every transition below, use `dandori COMMAND ID --person NAME --revision REV` plus the listed options. Include `--agent` when applicable. Read commands need neither identity nor revision unless shown.

## Results and errors

Exit `0` means success, `1` means a validation or workflow failure, `2` means incorrect usage and `3` means a storage or I/O failure. Check the exit code before using output. Plain results go to stdout and errors to stderr. With `--json`, read `ok`, `data` and `errors` on stdout. Inspect the rule, reason and suggested repair in each diagnostic. Don't use a preview as a saved revision.

Use a full ID or a unique prefix of 8 to 32 lowercase hexadecimal digits, optionally preceded by the kind marker such as `p-`. A title is a search term, not an ID.

## Inspect

### prime

`prime [--person NAME] [--json]` briefs an agent from one read-only workflow snapshot without creating or modifying `.dandori/`. It returns store state (`absent` or `present`), resolved person and `personSource` (`explicit`, `saved`, or `ask`), stable rule IDs, workflow-derived restricted actions, and live items grouped into `agent`, `personOnly`, and `waiting` with their next command and step skill.

`prime --session` emits a compact plain-text briefing capped at 8 KiB UTF-8 with project prose excluded. It accepts no `--json`, `--person`, `--patch`, or `--plugin` flags. If the exact hook invocation `dandori prime --session` fails due to a lock, broken store, or configuration error, it prints one fixed manual-retry line to stdout and exits `0`.

### check

`check` validates records, history, locks and relationships across the store. On success it gives counts by kind. Use it after [changing a workflow](custom-workflows.md).

### list

`list [--kind KIND] [--status STATUS] [--plan ID] [--match WORDS]` returns tree order. Combine filters to narrow the results. Quote multiple words. All must occur as whole words in the title or summary, ignoring case. Inspect `data.items` and diagnostics; invalid records don't hide the rest.

### show

`show ID` returns the item, revision and context, including related work and referenced design text. `show "PLAN#KEY"` returns one block. See [First run](first-run.md#find-it-again).

### next

`next [--plan ID] [--person NAME]` selects the first ready item in tree order, optionally by plan and effective assignee. Plain text gives design lookup addresses. JSON includes handoff context. If there is no ready item, look for waiting parents and unmet requirements. See [Everyday use](usage.md#when-nothing-is-ready).

## Write records

### create

`create --kind KIND --summary TEXT --person NAME --text-file FILE` creates a record. Use a single title and the [required sections](default-workflow.md#break-down-accepted-work) in order. The default summary limit is 240 Unicode scalar values. The result gives `data.id`, `data.status` and `data.revision`. See [the complete plan input](examples/label.md).

For a child, add `--parent ID`. Use `--assignee NAME` to override the owner as assignee. Repeat `--design PLAN#KEY` for linked blocks and `--depends TASK` for task prerequisites. These links must be valid in the same plan. Pass each declared custom field once with `--field KEY=JSON`. For a new task, pass the literal argument `complexity="simple"`, `complexity="involved"` or `complexity="complex"` after `--field`. Keep the JSON double quotes inside the argument, for example `--field 'complexity="simple"'` in Bash.

### replace

`replace ID --person NAME --revision REV --section TARGET --text-file FILE` changes one editable body without its heading. Targets include `Why`, `Design#decisions`, `summary` and `Notes` where permitted. See [returned plans](recipes.md#revise-a-returned-plan).

### import

`import ID --person NAME --reason TEXT` lets a person recover eligible draft body edits already on disk. It takes neither `--revision` nor `--text-file`. It cannot repair changed identity, history or structure. Use [replace](#replace) for normal edits.

## Plan review

Follow the [plan stages](default-workflow.md#from-draft-to-acceptance). The following transitions use the [shared write options](#options-shared-by-write-commands).

### submit

The author sends a draft to review. No extra arguments. See [revision after review](recipes.md#revise-a-returned-plan).

### withdraw

The author returns a plan from review to draft before a verdict. No extra arguments.

### review

`review ID` reads the submitted plan packet. Use `--json` to get the submission, round and citation units for a report.

### request

An independent reviewer supplies `--reason TEXT --text-file REPORT` with blocking findings. The plan returns to draft.

### pass

An independent reviewer supplies `--review REF --text-file REPORT` when no blockers remain. The result is a locked, passed revision, not acceptance.

### Plan reports

For current plans use a JSON object with `id`, `revision`, `submit` (the submission's history position), `round`, `findings` and `decisions`. Copy the identity from the review packet. Use arrays even when empty. Format 1 plans use the older reason or review reference without the structured report.

- Each finding has `severity` (`critical`, `major`, `moderate`, `suggestion`), `class` (`behavior`, `security`, `criterion`, `contradiction`, `other`), nonblank `likelihood`, `trigger`, `effect`, and `at`. Cite the packet's `unit`, `side` (`old` or `new`) and one-based `line` in `at`.
- For each previous open blocker, give its `id`, `result` (`open`, `resolved` or `advice`) and `reason`. Use the current packet, not an earlier revision.

### revise

The author clears a pass and returns the plan to draft for editing. No extra arguments. An accepted plan cannot be revised this way.

### approval-request

`approval-request ID [--approval-channel CHANNEL]` reads the exact approval subject and advice without accepting. The subject identifies the workflow, transition, item, owner, revision, pass and lock digest.

In a custom workflow, a child's step can have approvals and no `approvalPurpose`. Its subject names the owner of the root record, and only that person can approve it at a terminal. Anyone else with the step's role gets `approval.rejected`. If the role allows only somebody else, that person needs an external channel, and hints name it. Without an external channel nobody can run the step. The person with the role still gets `approval.rejected`. Everyone else gets `states.actor`, and so does `approval-request`. Under a root that has no owner, every approval is refused with `states.actor`.

### accept

Only the owner can accept. Use the transition form without `--agent`. Read the advice and confirm the exact revision at the terminal when prompted. Piped confirmation is refused. The default channel is `terminal`; do not pass a reference for it. A configured external channel uses `--approval-channel CHANNEL --approval-ref REF` with its [approval provider](workflow-reference.md#providers).

## Work on items

See [work and closure](default-workflow.md#work-and-closure) and the [task walkthrough](usage.md#start-and-finish-a-task). Use the [transition form](#options-shared-by-write-commands).

### start

The assignee starts an open, ready task. No extra arguments.

### block

The assignee pauses a task, epic or story with `--reason TEXT`. A format 2 story can pause while open or fixing.

### resume

The assignee restores the state before blocking. No extra arguments. [Unblock ancestors first](recipes.md#unblock-a-task).

### finish

Supply `--reason TEXT` with evidence. The owner closes a plan. The assignee closes a task, epic or story. For a reviewed story also pass `--text-file FILE` containing the CI evidence:

| JSON fields | Values |
| --- | --- |
| `pass`, `candidate` | History position of the latest code pass and reviewed commit SHA |
| `url`, `runId`, `attempt`, `conclusion` | HTTPS run URL with a path and no credentials, string ID, positive integer attempt and `success` |
| `checkout`, `tested` | `direct` and the tested commit, or `pr-merge` and the actual tested merge commit |
| `pr`, `head` | Only for `pr-merge`: positive PR number and PR head SHA |

The local HEAD and direct test commit must be the candidate or descendants with the same reviewed tree. The comparison excludes `.dandori/plans/`, `.dandori/.lock`, and `.dandori/INDEX.md`. For a PR merge, the PR head must meet that condition, and the merge must have that head as its second parent and match the reviewed tree. Keep the Git objects available locally. If a repository tracked a handwritten `.dandori/INDEX.md` before upgrading, finish outstanding reviews with the previous CLI or start a fresh review after moving that file, because pinned tree digests that included the old file will not match under the new exclusion.

### drop

The owner abandons a live item with `--reason TEXT`. Resolve live children or dependants first.

## Story code review

See [the review rules](default-workflow.md#story-code-review) and [submission recipe](recipes.md#submit-a-story-for-code-review). Except for `code-review`, use the [transition form](#options-shared-by-write-commands).

### submit-code

The assignee supplies `--text-file FILE`. Include `base` and `candidate` as full lowercase Git commit SHAs in JSON. Keep the original base and active implementer on resubmission. Optional `hits` list extra trigger objects with `id`, `location` and `reason`. If the diff requires more design, `supplement` maps missing block keys to explanations. With automatic reviewer selection, `choices` lists extra reviewer IDs with reasons (`id`, `reason`).

### code-review

`code-review ID [--reviewer ROLE]` reads the review packet, optionally for one selected role. Use `--json` to prepare reports.

### withdraw-code

The assignee withdraws a submission before the verdict with `--reason TEXT` and returns to fixing.

### request-code

The lead reviewer supplies `--text-file FILE` with blockers. Use a JSON object with `id`, `revision`, `submit`, `round`, `candidate` and `reports`. Include one report per selected role. Each repeats the five identity fields and adds `reviewer` (role ID), `person`, `agent`, `findings` and `decisions`. Use the [finding and decision fields](#plan-reports), but cite the code packet's unit object rather than a plan heading. The result may require handoff.

### pass-code

The lead reviewer supplies `--text-file FILE` in the [same format](#request-code) with no outstanding blockers. This moves the story to `reviewed`, not `done`.

### revise-code

The assignee reopens reviewed work with `--reason TEXT`. Check the resulting state before resubmitting.

### reassign-code

At handoff, the owner supplies `--reason TEXT --text-file FILE`. The JSON object names the new implementer with `person` and `agent`. Use a different implementer.

### authorize-code

For a workflow that routes exhausted rounds to `decision`, the owner supplies `--reason TEXT` to allow another batch. The default route is handoff.

## setup

`setup --agent TARGET [--agent TARGET ...] [--no-session-hook | --session-hook] [--dry-run] [--json]` installs the active workflow's pinned skills, manages one `<!-- dandori:begin -->` ... `<!-- dandori:end -->` pointer block in `AGENTS.md`, and writes checkout-local ownership to `.dandori-setup.json`. `claude` and `omp` share `.claude/skills`; `codex` and `agy` share `.agents/skills`. Select each target once. Only an explicit `--agent claude` manages the local `SessionStart` hook (`dandori prime --session`) in `.claude/settings.local.json`. Pass `--no-session-hook` to disable and remember off across upgrades, or `--session-hook` to restore it (both require `--agent claude`).

`setup --uninstall [--dry-run] [--json]` removes all receipt-owned skill files across both roots, the recognized `AGENTS.md` block, the owned local Claude hook, and `.dandori-setup.json` without loading the project workflow. It leaves unrelated files and your saved account person preference untouched.

`setup --default-person NAME [--dry-run] [--json]` saves your account-wide default person name in `dandori/person.json` under your OS config directory (`APPDATA` on Windows, `XDG_CONFIG_HOME` or `HOME/.config` on macOS and Linux). `setup --clear-person [--dry-run] [--json]` removes it. Both are standalone and cannot be combined with `--agent`, `--uninstall`, `--root`, `--patch`, or `--plugin`. See [Install Dandori](install.md) and [setup recipes](recipes.md#install-configure-and-remove-project-setup).

## Store maintenance

### reindex

`reindex [--person PERSON] [--agent AGENT] [--dry-run] [--json]` regenerates `.dandori/INDEX.md` from the validated store graph without modifying any record. Every guarded write refreshes `.dandori/INDEX.md` automatically.

If a regular file already exists at `.dandori/INDEX.md` without the generated marker or a recognized generated merge conflict, Dandori refuses with `store.index_occupied` before changing any file. Rename or remove that file, commit the change if tracked, and retry.

After a local Git merge, resolve record conflicts first, run `dandori reindex`, stage `.dandori/INDEX.md`, and run `dandori check`. Do not hand-merge generated index conflicts; `dandori reindex` replaces recognized generated conflicts from the resolved records. On a nonempty all-legacy store with no index, `dandori check` warns with `store.index_stale` and exits 0; on a readable or mixed store, or when an existing index is stale or conflicted, `dandori check` exits 1.

### migrate-store

`migrate-store [--person PERSON] [--agent AGENT] [--dry-run] [--json]` moves legacy `.dandori/plans/<full-id>/plan.md` roots and their children to readable `<slug>-<short-id>` stems without changing any record bytes, revisions, seals, or test locks.

Before upgrading a checkout:

1. Keep a clean Git checkout or backup, and stop other writers on the same checkout.
2. Run `dandori migrate-store --dry-run` to inspect every directory rename, record mapping, and index action without mutating disk.
3. Run `dandori migrate-store`, verify `dandori check`, confirm a second `dandori migrate-store --dry-run` lists zero operations, and commit the renames separately from lifecycle edits.

Upgrade every Dandori binary that reads or writes the repository. Older binaries do not recognize readable stems and report `store.filename_mismatch` or `store.misplaced` with advice to rename files back. Ignore that advice and upgrade the binary instead of undoing migration by hand.

If migration stops mid-way, a single `.moving-<stem>` staging directory remains under `.dandori/plans/`. Read commands (`show`, `list`) keep finding records by ID, while `check`, `reindex`, and ordinary writes refuse with `store.migration_pending`. When `--json` is passed on an interrupted migration, the failure envelope includes `data.failedOp` and `data.lastConfirmed` alongside `ok: false` and `errors`. Rerun `dandori migrate-store` to resume from the last confirmed step.

If a Git merge places a legacy-named child inside an already migrated readable root, `check` and writes refuse with `store.mixed_layout`. Run `dandori migrate-store` to rename that validated child in place without re-staging the root. If Git instead leaves a new child inside an orphan legacy root directory (with no `plan.md`), `check` and `migrate-store` refuse with `store.root_missing`. A person must inspect the child against Git history, move it into the readable root's kind directory or recreate it cleanly, remove the empty legacy folder, and run `dandori reindex` and `dandori check`; agents must never edit or move `.dandori` files by hand.
