# Working on dandori

The first plan is hand-written while there is no CLI. Only a person can accept it, after the reviewer reports a pass. Do not break the plan into epics, stories or tasks before acceptance.

Once the CLI exists, call `dandori next` to find the first ready task. Read its acceptance criteria and design blocks before starting it. Use the CLI for every change to dandori records, including prose, links and status. Pass text through a file or stdin. If the CLI refuses a change or lacks the operation, report that to the user. Never edit a record or recompute its seal to bypass a refusal.

Never run `dandori accept` for the owner or supply the confirmation. Ask the owner to review the passing revision and confirm it at a terminal. Local acceptance records an attestation, not proof of identity.

## Development tools

The first implementation will add `mise.toml` with a pinned Dart SDK. Once it exists, run all project commands as mise tasks. Use `mise run setup` for dependencies and development skills. Orca runs `mise run setup` automatically on new worktrees via `orca.yaml`. Use `mise run skills` to install the pinned selection from the official Dart skills repository.

Keep `.agents/skills/` and `.claude/skills/` local. Commit the manifest and installer, not installed copies. Commit any skills that dandori ships to users as product source outside those directories.

## Tests and evaluations

Run the full suite only on CI, on Windows, macOS and Linux. Never run it on the owner's PC. The planned `mise run test` task must require one test file, a name filter or a tag. Refuse an empty target. Guard `mise run test-all` with `CI=true`. Never set `CI` locally to bypass the guard.

Use the in-memory store for most tests. Limit filesystem access to a small set of integration tests, each with one temporary directory that it deletes after all handles close. Run future skill tests only on CI. Check behavior, never the wording of skill prose.

- Use only self-contained fixtures in the test tree and files the product ships and executes, such as the CLI, its output and runtime schemas. Never read README, this file, real plans, design notes, roadmaps or other prose. Flag any test that does as a blocking review finding.
- Specify behavior or shipped files. Put examples people execute in shipped files and test those files. Check documentation only in a separate job the owner requests. It must not gate code changes.
- Assert outcomes and event order. A slow runner must never turn a passing test into a failure. Never assert a wall-clock upper bound or sleep to let work finish.
- Wait for readiness, acknowledgements, completion events or exit handles. A kill request or a launcher's exit does not prove a child exited. Await child exit and handle closure before reusing a lock or removing a directory.
- Drive deadlines with a fake clock or trigger a timeout once the operation reaches the intended point. Use one injected clock per test for every write, read, filter, retention check and expiry, including database queries. Never compare a fixed fixture date to real time.
- Use real time only for a generous outer hang guard measured in minutes. Expiry is never an expected result. If a poll exhausts its attempts, fail with the event it awaited. Do not poll in place of an available event.
- Keep real operating system coverage for pipes, locks and processes. Synchronize on events. Use unique temporary directories, absolute paths and explicit child working directories and environments. Never change the process working directory or shared environment.
- Assert work counts in CI. Keep timing in opt-in benchmarks or nightly reports. Retry only setup downloads. Never rerun a failing test to get a pass. Fix the cause and name the broken rule in the commit or pull request.
