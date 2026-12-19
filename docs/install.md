# Install Dandori

[Docs](index.md)

Build the CLI from source on Windows, macOS or Linux. You need Git, [mise](https://mise.jdx.dev/getting-started.html) and network access for the first build. You don't need a separate Dart installation. [The project configuration](../mise.toml) pins the SDK.

## Build from a checkout

```sh
git clone https://github.com/sh1ny/dandori.git
cd dandori
```

Choose a tag or commit before building. To reproduce a particular version, run `git switch --detach REV` with its tag or commit in place of `REV`. Otherwise stay on the default branch. Read the build tasks before running them, because mise runs project code.

```sh
mise install
mise run setup
mise run build
```

Setup fetches dependencies and installs development skills in the checkout. It does not configure your own project. For that, see [workflow skill setup](commands.md#setup).

## Put the executable on your path

Copy `build/dandori.exe` on Windows or `build/dandori` on macOS and Linux to a directory on your `PATH`. Keep the checkout if you want to run the examples. The executable includes the default workflow.

Open a new terminal outside the checkout and any existing Dandori project. Run `dandori --help`. Look for the `plan` kind and the `create` command. If the shell cannot find it, check the directory on `PATH` or invoke the file by its full path. If help lists different kinds, try an empty directory outside any project.

## Upgrade

Keep the old executable and a copy of the project, including `.dandori/`. Fetch tags with `git fetch --tags`, select the new revision and repeat the build. Run the new executable's [check](commands.md#check) on the copy with the same workflow and patches before replacing the old executable. If a record fails, keep the old version while you check the workflow and release notes. Do not repair seals by hand.

Next: [First run](first-run.md) · [Install workflow skills](recipes.md#install-workflow-skills)
