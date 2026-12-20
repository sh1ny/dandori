# Install Dandori

[Docs](index.md)

Installing Dandori has two separate steps: building the `dandori` CLI once on your machine, and configuring each project where you want to use it.

## 1. Build the CLI from source

Build on Windows, macOS, or Linux. You need Git, [mise](https://mise.jdx.dev/getting-started.html), and network access for the first build. [The project configuration](../mise.toml) pins the Dart SDK.

```sh
git clone https://github.com/sh1ny/dandori.git
cd dandori
```

Choose a tag or commit before building with `git switch --detach REV`, or stay on the default branch. Read the tasks in `mise.toml` before running them because mise runs project code.

```sh
mise install
mise run setup
mise run build
```

`mise run setup` fetches Dart dependencies and installs Dandori's own development skills inside this checkout. It does not configure your other projects.

Copy `build/dandori.exe` on Windows or `build/dandori` on macOS and Linux to a directory on your `PATH`. Open a new terminal outside the checkout and run `dandori --help`. Confirm that `prime`, `setup`, `plan`, and `create` appear.

## 2. Save your account name (once per OS account)

Dandori stores your default person name outside any repository so it crosses projects without committing personal identity to Git:

- Windows: `%APPDATA%\dandori\person.json`
- macOS and Linux: `$XDG_CONFIG_HOME/dandori/person.json` or `$HOME/.config/dandori/person.json`

Preview and save your name:

```sh
dandori setup --default-person alex --dry-run
dandori setup --default-person alex
```

Only `dandori prime` reads this saved default. Write commands still require an explicit `--person` flag, and saving a name never authorizes an agent to accept a plan or approve a test. Change your saved name by running `dandori setup --default-person NEWNAME`, or remove it with `dandori setup --clear-person`.

## 3. Configure a project

In your project directory, preview what Dandori will install before writing anything:

```sh
dandori setup --agent codex --dry-run
dandori setup --agent codex
```

Supported targets are `claude`, `omp`, `codex`, and `agy`. You can pass `--agent` more than once. You can also bootstrap a project before any skills exist by asking your agent to run `dandori prime` or `dandori setup --agent <target> --dry-run`.

### Which files travel with a clone

- **Committed with the project.** `AGENTS.md` contains one short managed block between `<!-- dandori:begin -->` and `<!-- dandori:end -->` that tells any agent to run `dandori prime`. When a teammate clones the repository or opens a new worktree, Dandori recognizes the shipped block without a local receipt and upgrades or removes it without touching surrounding text.
- **Stay local and out of Git.** `.dandori-setup.json` is the checkout-local setup receipt, `.dandori-setup.lock` is the empty lock file that coordinates concurrent setup runs, and `.claude/settings.local.json` holds the local Claude hook when installed. Add them to your local `.git/info/exclude` if you want Git status to ignore them. Dandori never edits your ignore files.

### Claude Code automatic session context

Only an explicit `--agent claude` installs a synchronous `SessionStart` hook in `.claude/settings.local.json` at the project root running `dandori prime --session`.

- **Checkout-local scope.** Dandori writes only to `.claude/settings.local.json` and never modifies shared `.claude/settings.json`.
- **Requirements.** `dandori` must be on `PATH`, and you must trust the project in Claude Code.
- **Opt out and keep skills.** Run `dandori setup --agent claude --no-session-hook`. Dandori keeps the skills and `AGENTS.md` block, removes only its owned hook group, and remembers `claudeSessionHook: false` in `.dandori-setup.json` across future upgrades and multi-target installs.
- **Turn it back on.** Run `dandori setup --agent claude --session-hook`.
- **Hand deletion versus opting out.** Deleting `.claude/settings.local.json` or removing the Dandori group by hand does not opt out permanently; the next `dandori setup --agent claude` repairs it. Running `dandori setup --uninstall` removes `.dandori-setup.json` and forgets the opt-out choice, so a later fresh Claude setup defaults back to enabled.

## Upgrade, conflicts, and uninstall

1. Keep the old executable and a backup copy of your project, including `.dandori/`.
2. Pull the new revision, rebuild `dandori`, and run `dandori check` on the copy before replacing the binary.
3. Re-run `dandori setup --agent <target> --dry-run` in your project to preview skill and `AGENTS.md` updates, then run without `--dry-run`.
4. If setup reports a conflict on a locally edited skill file, edited `AGENTS.md` block, or edited Dandori hook, save or revert your local edit and retry. Do not delete `.dandori-skills-setup-journal.json` after an interrupted run; repeat the same setup command so Dandori can recover safely.
5. To remove Dandori's installed skills, `AGENTS.md` block, local Claude hook, and `.dandori-setup.json` from a project without touching your user files or saved account name, run `dandori setup --uninstall --dry-run` and then `dandori setup --uninstall`. Uninstall leaves the empty `.dandori-setup.lock` file in the project root by design so concurrent setup commands share one lock.

Next: [First run](first-run.md) · [Everyday use](usage.md) · [Command reference](commands.md#setup)
