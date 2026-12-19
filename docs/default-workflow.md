# The default workflow

[Docs](index.md)

A plan records what should change. Its owner decides whether to proceed after review. Tasks describe the work. A story groups tasks whose code should be reviewed together. These rules come from the [default workflow](../lib/workflows/default.yaml); a project can [replace them](custom-workflows.md).

## From draft to acceptance

1. The author creates a `draft`. The [sample plan](examples/label.md) shows the required headings in order. Write the reason in Why, the change in What and the limits in Risk. Describe the sequence in Plan and the decisions in Design. Give observable Acceptance criteria. List Open questions or write `None.`. Keep discussion in Notes.
2. The author [submits](commands.md#submit) the draft. During `review`, an independent reviewer reads the [review packet](commands.md#review). The author can withdraw it. A request for changes also returns it to `draft`.
3. A pass records locks on the reviewed text and moves the plan to `passed`. It does not allow tasks yet. If the text needs to change, [revise](commands.md#revise) clears the locks and starts another draft.
4. The owner checks the exact revision and any advice, then [accepts](commands.md#accept) at a terminal. Local acceptance records an attestation, not proof of identity. An agent must not confirm it. The plan is now `accepted`. Only Notes can change; children can now be created.

A reviewer describes what can go wrong, how likely it is and where it happens. Major or critical findings about behavior, security, an unmet criterion or a contradiction can block a pass. Other findings become advice in Notes. Later rounds focus on the diff and prior blockers. A new finding on unchanged text must be critical to block. Blocking open questions also prevent a pass. See [report fields](commands.md#plan-reports).

## How much design to write

In Risk, fill in `Users`, `Threats`, `Scale` and `Good enough`. In Design, start with `### [triage] Scope`. Answer these six questions in order: does the change touch several components, stored state, concurrent work, a boundary, high volume or potential harm? Use the keys and separators in the [example](examples/label.md). Give an inspected location and reason for every answer.

- All `no`: write `context` and `decisions` blocks.
- Any `yes` or `unsure`: also write `interactions`, `state`, `limits` and `verification`. A hit on `components` sets at least medium risk; the other hits set high risk.

A block starts with `### [key] Title`. A child can refer to it by `PLAN#key`. A task has its own Triage rows and Design detail lines (`key: explanation`). A line can refer to a matching plan block declared on the task. Rate complexity separately as `simple`, `involved` or `complex`. Triage and design detail stay fixed once created.

## Break down accepted work

| Kind | Can contain | What to write before Acceptance and Notes |
| --- | --- | --- |
| Plan | Epics, stories or tasks | The proposal above |
| Epic | Stories or tasks | Outcome |
| Story | Tasks | Scenario |
| Task | Nothing | Triage, Design detail, Work |

Use a direct task for a single piece of work. Add a story when you need the code review below. Add an epic to group outcomes. Use [create](commands.md#create) to assign work, link design blocks and name prerequisites. Without an explicit assignee, the plan owner is responsible. The creator or owner can change an open child's description and Acceptance. Only the assignee can edit a live child's Notes.

## Work and closure

A task starts `open`. It can [start](commands.md#start) when its dependencies are done and no ancestor is blocked. Starting makes it `active` and freezes Work and Acceptance. Blocking pauses an open or active task. [Resume](recipes.md#unblock-a-task) restores its previous state. Finish an active task with evidence. A dropped task is not a completed dependency.

Close parents separately, from the bottom up. Finish requires closed children and at least one completed child. The assignee finishes an epic or reviewed story. The owner finishes the plan. To abandon work, the owner [drops](commands.md#drop) it after dealing with live children or dependants. `done` and `dropped` are final.

## Story code review

After the tasks close, the assignee [submits committed code](recipes.md#submit-a-story-for-code-review). Dandori compares the candidate with a fixed base. Task complexity and risk set a minimum review level. The diff can raise it, never lower it. For instance, a path segment named `auth`, `security` or `permissions` raises the level to high.

| Level | Required reviews |
| --- | --- |
| Low | Correctness |
| Medium | Also simplicity and adversarial review |
| High | Also security and performance |

Dandori prepares packets and checks reports. Arrange for independent reviewers to read them. A request normally moves the story to `fixing`. Fix and resubmit against the same base. A pass moves it to `reviewed`. If the code changes, reopen review rather than reusing the pass. After three verdict rounds, a further fix requires `handoff` to a different implementer under the default policy. The owner [reassigns](commands.md#reassign-code) it. Prior blockers carry over. A pass on round three still counts.

To finish, provide [successful CI evidence](commands.md#finish) for the reviewed tree. Do this before adding unrelated code to the branch.

## Older records

New plans use format 3. Format 2 plans have Risk and structured review but no mandatory design triage. Format 1 plans predate both. Stories and tasks now use format 2. Format 1 stories close without the code review step; format 1 tasks lack the new triage and complexity fields. Epics use format 1. Read the stored format and the action suggested for that item. Do not change its version by hand.

Next: [Recipes](recipes.md) · [Commands](commands.md) · [Custom workflows](custom-workflows.md)
