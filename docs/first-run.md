# Create your first draft

[Docs](index.md)

This exercise replaces an ambiguous button label. You only need the [CLI](install.md) and [label.md](examples/label.md). Save the file as plain UTF-8 in a new, empty directory outside any project. Open a terminal there.

## Create a plan

```sh
dandori create --root . --kind plan --person alex --summary "Clarify the export button" --text-file label.md --json
```

`alex` is the owner of this practice plan. `--root .` tells Dandori where to start the project. The input file stays where it is. Dandori writes a separate record to `.dandori/plans/ID/plan.md` with status `draft`. Save `data.id` and `data.revision` from the JSON result. If creation fails, check that you saved the raw Markdown, not a web page.

## Find it again

```sh
dandori list --match export
```

Look for the title `Name the export format on the button`. In the next two commands, replace `ID` with the full `p-` identifier from the result.

```sh
dandori show ID
dandori show "ID#decisions"
dandori check
```

The first command shows the plan. The second isolates the decision about the label. The last checks the stored records and their links. A successful check doesn't mean the plan has passed review. Stop here. Nothing in this exercise needs approval.

To repeat the exercise automatically, run [walkthrough.py](examples/walkthrough.py) with Python 3.10 or later from the source checkout: `python docs/examples/walkthrough.py`. It finds `dandori` on `PATH` or takes the executable path as its first argument. It uses disposable projects and also tries a stale edit, skill setup and both [workflow examples](custom-workflows.md).

Next: [Everyday use](usage.md) · [Default workflow](default-workflow.md) · [Command reference](commands.md#create)
