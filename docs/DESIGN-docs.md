# Dandori documentation design

The [README draft](README-draft.md) links to three proposed pages: `docs/install.md`, `docs/first-run.md` and `docs/index.md`. The links are relative to the repository root. Once all three pages exist, move the draft to `README.md` and delete `docs/README-draft.md`.

## Where readers start

Start with Install Dandori, skip to First run if you already have the CLI, or browse Docs. First run ends with a draft you can find and inspect. From there, choose Everyday use to work on an existing project or Default workflow to learn what happens when you submit the draft.

Put a Docs link back to `docs/index.md` at the top of each guide. End each guide with the next choices in the map. Use relative links so a reader browsing a release tag stays on that version.

## Page map

Page paths below are relative to `docs/`. The index lists only reader guides, grouped by the questions in the first column. Keep design notes in `docs/design/`. Move this proposal there after acceptance and replace the draft link with a link to the published README when it goes live.

| Reader's question | Page and scope | Where to go next |
| --- | --- | --- |
| Where do I start? | `index.md` points to every page below. Mark the roadmap as future work. | Install or First run for newcomers; Recipes or Commands for returning readers. |
| How do I get the CLI? | `install.md` lists supported platforms (Windows, macOS and Linux), prerequisites, how to choose a revision, build from source, locate the executable, check help outside the checkout and upgrade. Distinguish developer setup from installing workflow skills. | First run; Commands for `setup`. |
| Does it work? | `first-run.md` walks through one small proposal in an empty directory. Supply the complete input file, create a draft with an explicit root, find it by title, open it by ID and check the store. Show where the Markdown went. Stop before review. | Everyday use; Default workflow. |
| What should I work on? | `usage.md` follows a work session: find a plan, ask for ready work, read the task and linked design blocks, start work and record evidence. Explain what to do when nothing is ready or a parent needs attention. | Recipes; Default workflow; Commands. |
| Why can't I do that yet? | `default-workflow.md` explains who can change what and when under the default workflow. Cover record layouts, design triage, plan review and revisions, owner acceptance, locks, optional nesting, dependencies, task states, story code review and closure. Distinguish older records from newly created ones. | Recipes for a specific outcome; Commands for syntax; Custom workflows to change a rule. |
| How do I change the rules? | `custom-workflows.md` shows how to patch the default workflow in one project and when to supply a replacement workflow. Compare the resulting help and validate a sample record. Explain when a named check or action needs an external program. | Workflow reference; Commands for loading layers and granting access; Recipes. |
| How do I fix or finish this? | `recipes.md` groups short, independent tasks: revise a returned plan, recover from a stale revision, unblock a task, submit a story for code review, and install workflow skills. Give each a starting state, steps, a visible result and a way to diagnose failure. | Default workflow; Commands; Workflow reference. |
| What arguments can I pass? | `commands.md` owns CLI syntax, input files, output, exit codes and diagnostics. Group commands by purpose as below. | Default workflow; Custom workflows; Recipes. |
| What can I put in YAML? | `workflow-reference.md` owns the supported YAML subset, project file location, schema versions, keys, types, defaults, constraints, path resolution and patch order. Include skills, provider declarations, approvals and plugin contracts. | Custom workflows for a walkthrough; Commands for CLI options. |
| What might change? | `roadmap.md` lists public proposals and decisions that have not shipped. | [Project issues](https://github.com/sh1ny/dandori/issues) for public proposals; release notes and the index for available features. |

## One home per fact

Use one heading per command in `commands.md`, even when several kinds share it. Give host options (`--root`, `--patch`, `--plugin`, `--json`, `--dry-run`, `--help`) and options shared by write commands (`--person`, `--text-file`, `--revision`) separate sections. Link each command to the options it accepts. Document which flags can be combined.

- **Inspect:** `--help`, `check`, `list`, `show`, `next`.
- **Write:** `create`, `replace`, `import`.
- **Review a plan:** `submit`, `withdraw`, `review`, `request`, `pass`, `revise`, `approval-request`, `accept`.
- **Work on items:** `start`, `block`, `resume`, `finish`, `drop`.
- **Review code:** `submit-code`, `withdraw-code`, `code-review`, `request-code`, `pass-code`, `revise-code`, `reassign-code`, `authorize-code`.
- **Install workflow skills:** `setup`.

Mark which command names come from the default workflow. A project can change them. Point readers to help in their project for its actual commands. Keep YAML keys under their full path in `workflow-reference.md`.

Link each recipe to the relevant rule and command or setting instead of repeating their definitions. Link each command entry to its workflow rule and a worked example where available.

For example, the default workflow page explains why a passing review does not permit child tasks yet. The `accept` entry describes the terminal prompt and what it records. The first run never asks the reader to approve a sample plan.

## What counts as evidence

Read the files at the revision being documented. If help, implementation and an example disagree, record the discrepancy and withhold the disputed instruction until someone resolves it.

| Claim | Check against |
| --- | --- |
| Installation and build output | `pubspec.yaml`, `mise.toml`, `tool/build_native.dart`. The source route uses `mise run setup` and `mise run build`, producing `build/dandori` or `build/dandori.exe`. Do not describe a package install. `pubspec.yaml` sets `publish_to: none`. |
| Commands and results | Start at `bin/dandori.dart`. Check host flags and project discovery in `lib/src/cli.dart`, skill installation in `lib/src/setup.dart`, and help and dispatch in `lib/src/engine.dart`. Compare actual output with `lib/src/discovery.dart` and the relevant handler. |
| Default workflow | Read `lib/workflows/default.yaml`, following each kind's `createFormat` to its layout and transitions. Check review and evidence rules in `lib/src/review.dart`, `lib/src/code_review.dart` and `lib/src/approval.dart`. Read the bound instructions in `lib/workflows/skills/`. |
| Custom settings | Check `lib/workflows/schema-v1.yaml` for defaults, then `lib/src/yaml_subset.dart`, `lib/src/workflow_loader.dart` and `lib/src/workflow_patches.dart` for what the loader accepts. Check external calls in `lib/src/plugin_transport.dart`. |

### Verify examples with the real CLI

Ship runnable scripts and their inputs in `docs/examples/`. Link to those files from guides. Propose a separate CI job, `docs-check`, for the owner to add. It builds the target revision and runs those files on Windows, macOS and Linux (Ubuntu). The job must not gate code changes. Product tests must never read documentation.

Until the job exists, the Docs upkeep bot builds the target revision and runs the same files on its own runner. It reports which platforms it did not cover.

1. On each runner, invoke the executable by absolute path in a fresh temporary directory outside the checkout. Start with `--help`, then follow the first run exactly. Never point examples at the repository's own records.
2. Prepare each recipe's starting state in isolation. Feed text through files or stdin and use the IDs and revisions returned by the CLI. Never edit a stored record to make an example pass.
3. Compare exit status, output and stored state with the promised result. For example, after creation, `list` must find the title, `show` must return the draft and `check` must succeed. For a stale write, verify refusal and an unchanged revision. Run custom examples with their own configuration and compare help with the default. Use a disposable Git repository for comparisons that need commits.
4. Leave owner confirmation to a person at a terminal. The bot reports any unverified interactive step. It never accepts a plan. Close handles and remove the temporary project after each run.

Use `test/workflow_help_test.dart`, `test/discovery_test.dart` and `test/workflow_native_test.dart` to find cases worth demonstrating. Check `createFormat` in `lib/workflows/default.yaml` before using a fixture. New plans use format 3, stories and tasks use format 2, and epics use format 1. The patch in `test/support/legacy_formats.dart` selects plan format 2 and story and task format 1. Check those older records and format 1 plans separately from new records.

## Roadmap policy

Give each entry a concrete outcome, a public source, a status (**proposed** or **planned**) and a last-reviewed date. Reserve **planned** for an owner decision. Omit private discussions, speculative dates and instructions for unreleased features. A merged change ships only when a tagged release includes it. Then move the explanation to its page, link the release notes and remove the future entry.

## Release checklist

The Docs upkeep bot owns this check for every release that changes what a reader can install, run, configure or observe. It receives the release tag or candidate and the prior tag. Resolve both to commits and record them. For the first release, mark the baseline absent and check every page. For a candidate, prepare changes on a docs branch with a draft PR. Merge only after the final tag matches the candidate. If the commits differ, repeat the checks against the final tag and update the PR before merging.

- [ ] Compare the two revisions, including build scripts, help, workflow files, skills and changed behavior in tests. Map each visible change to its page. Report a release with no docs impact explicitly.
- [ ] Check that the README still describes the product and every link works. Follow the install and upgrade paths on every platform listed in `docs/install.md`. Check index links and section anchors at the target revision.
- [ ] Compare default and custom help, command options, input formats, JSON results, errors and exit codes. Update the command reference and affected examples together.
- [ ] Check new and existing record formats, permissions, review steps, locks, skills, settings and patch behavior. Note any migration steps where readers first encounter the change.
- [ ] Verify First run and each recipe with `docs-check` if available. Otherwise, run the same files on the bot's own runner. Report any platforms listed in `docs/install.md` that the checks did not cover. Refresh output excerpts. Reproduce any screenshots and replace or remove those that no longer match.
- [ ] Reconcile the roadmap with the release. Report the two revisions, pages changed, checks and platforms covered, failures and any steps still needing a person. Send the proposed edits for review and leave acceptance to the owner.
