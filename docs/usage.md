# Everyday use

[Docs](index.md)

Open a terminal in your project. Dandori looks for the nearest `.dandori` directory. When working across checkouts, use [an explicit root](commands.md#host-options) so you know which records you are changing.

## Pick up work

1. Run [list](commands.md#list) and find the plan by title. Use `dandori list --plan PLAN` to see its children. Replace capitalized arguments here with real values.
2. Ask [next](commands.md#next) for work: `dandori next --plan PLAN --person NAME --json`. Read the recommendation before acting. Asking does not reserve anything.
3. Run [show](commands.md#show) on the task. Read its work, acceptance criteria, design detail and referenced plan blocks. To read a particular decision, use `dandori show "PLAN#decisions"` if that key exists.
4. Check the assignee and take the current revision from `dandori show TASK --json`. Use the same person throughout. If an agent acts for that person, identify it with `--agent` on the writes.

## Start and finish a task

```sh
dandori start TASK --person NAME --revision REV
dandori show TASK --json
```

Wait for `active` before changing code. Do the work and check each acceptance criterion. Take the new revision from the second command. Run `dandori finish TASK --person NAME --revision NEWREV --reason "EVIDENCE"` with the actual check and its result in place of `EVIDENCE`. For example, name the test that showed a cancelled export leaves no partial file.

Ask for the next task again. Finishing a task doesn't close its parents. If the next action is a story review, [submit the committed changes](recipes.md#submit-a-story-for-code-review).

## When nothing is ready

Check `dandori list --plan PLAN` for active or blocked work. Inspect dependencies and ancestors with `show`. A passed plan still needs its owner. A parent with closed children may need a separate review or finish command. If a record is invalid, use `dandori check --json` and read the diagnostic before retrying. Don't edit the stored Markdown to move past a refusal.

Next: [Recipes](recipes.md) · [Default workflow](default-workflow.md) · [Commands](commands.md)
