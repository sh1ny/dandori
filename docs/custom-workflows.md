# Change a workflow

[Docs](index.md)

Use a patch when you like the [default workflow](default-workflow.md) except for one rule. Replace it when your work has different kinds of records or steps. Try changes in a disposable project first. The new workflow must still validate existing records and their history.

## Try a patch

Save [propose.yaml](examples/propose.yaml) beside [label.md](examples/label.md) in a new directory. Compare help before and after the patch:

```sh
dandori --root . --help
dandori --root . --patch propose.yaml --help
```

Look for `propose`. The patch changes the submit command for format 3 plans. Older formats still use `submit`, so both names can appear. A command-line patch lasts one invocation. To keep it, create a `.dandori` directory here and copy the patch to `.dandori/workflow.yaml`.

Follow [First run](first-run.md#create-a-plan) in this directory. Use `dandori propose ID --person alex --revision REV` with the returned values. Look for `review` in the result. Run `dandori check` with the patch still in place. Removing it can make the recorded command unrecognizable.

## Replace the workflow

Start in a different empty directory. Save [bulletin.yaml](examples/bulletin.yaml) as `.dandori/workflow.yaml` and [notice.md](examples/notice.md) as `notice.md` in the project root. This project publishes notices. The owner moves a draft straight to publication.

```sh
dandori --help
dandori create --kind notice --summary "Weekend hours" --person alex --text-file notice.md --json
```

Help now lists `notice` and `publish` rather than plan review. Take `id` and `revision` from creation and substitute them below.

```sh
dandori publish ID --person alex --revision REV
dandori show ID
dandori check
```

The `publish` result should say `published`. The file needs only a title and Message because the format declares one section. Compare the `initial` step, the edge and the terminal step in the YAML. [Run both examples automatically](first-run.md#find-it-again) if you want to experiment without keeping a project.

## When a rule needs code

Use a named check to decide whether a path is available. Use an action to supply declared section or evidence values. If the handler isn't built in, declare a provider and [grant its executable](commands.md#host-options) explicitly. Review that program first. A YAML file alone cannot authorize running it.

Next: [Workflow reference](workflow-reference.md) · [Commands](commands.md) · [Recipes](recipes.md)
