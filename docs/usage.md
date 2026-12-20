# Everyday use

[Docs](index.md)

In any configured project, start a session by asking your agent a plain question. Dandori stores workflow state in `.dandori/`, so fresh sessions pick up where you left off.

## The daily loop

1. **Ask "What's next?"** Your agent reports three groups: work the agent can do now, decisions reserved for you, and items waiting on dependencies or another person.
2. **Review and decide.** For a passed plan or a locked-test change, the agent shows the approval details and reviewer advice, then hands you the exact `dandori accept` or `dandori approve-test` command. Run it yourself at a terminal.
3. **Work on ready tasks.** Tell your agent to pick up the next ready task. It selects the task, reads its acceptance criteria and design notes, makes the change, and reports the result.
4. **Check CI before closing stories.** After an independent code review passes a story, ask your agent to check CI on the reviewed commit. Once it reports that all required platforms passed, approve finishing the story; if any platform failed, ask for a fix instead.
5. **Stop for the day.** Tell your agent to finish the active task or commit work in progress. The next session will resume from the saved records.

## Managing your saved name and setup

- **Change or clear your account name.** Run `dandori setup --default-person NEWNAME` or `dandori setup --clear-person`. Your preference lives outside the repository, so switching projects does not change it.
- **Override for one briefing.** Run `dandori prime --person NAME` without altering the saved preference.
- **Upgrade project setup.** Run `dandori setup --agent <target> --dry-run` to preview skill, `AGENTS.md`, and hook updates, then run without `--dry-run`.
- **Disable or re-enable the Claude session hook.** Run `dandori setup --agent claude --no-session-hook` to keep skills and `AGENTS.md` without automatic startup context across upgrades, and run `dandori setup --agent claude --session-hook` to restore it.
- **Remove setup from a project.** Run `dandori setup --uninstall --dry-run`, inspect the preview, and then run `dandori setup --uninstall`. User files and your saved account name stay untouched.

## When nothing is ready

Ask your agent:

> "Why is nothing ready?"

It reports the unmet prerequisite, live child, dependency, or required actor blocking progress, or flags any invalid record. Never edit stored Markdown files or seals by hand to bypass a refusal.

Next: [Recipes](recipes.md) · [For agents](for-agents.md) · [Command reference](commands.md)
