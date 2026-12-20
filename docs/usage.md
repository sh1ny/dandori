# Everyday use

[Docs](index.md)

In any configured project, start a session by asking your agent a plain question. Dandori keeps the workflow state in `.dandori/`, so fresh sessions pick up where you left off.

## The daily loop

1. **Ask "What's next?"** Your agent runs `dandori prime` and reports three groups: work the agent can do now, decisions reserved for you, and items waiting on dependencies or another person.
2. **Review and decide.** For a passed plan or test-lock change, read the advice from `dandori approval-request ID` and run the owner command (`dandori accept` or `dandori approve-test`) yourself at a terminal.
3. **Work on ready tasks.** Tell your agent to pick up the next ready task. It uses `dandori next` for task selection, `dandori show` for acceptance criteria and design blocks, and `--person` plus `--agent` on every delegated write.
4. **Check CI before closing stories.** After an independent code review passes a story, verify that CI succeeded on the reviewed commit before finishing the story with the CI run URL and metadata.
5. **Stop for the day.** Leave uncommitted changes clean or committed, and close any finished tasks. The next session runs `dandori prime` and resumes from the current records.

## Managing your saved name and setup

- **Change or clear your account name:** run `dandori setup --default-person NEWNAME` or `dandori setup --clear-person`. Your preference lives outside the repository, so changing projects does not change it.
- **Override for one briefing:** run `dandori prime --person NAME` without altering the saved preference.
- **Upgrade project setup:** run `dandori setup --agent <target> --dry-run` to preview skill, `AGENTS.md`, and hook updates, then run without `--dry-run`.
- **Disable or re-enable the Claude session hook:** use `dandori setup --agent claude --no-session-hook` to keep skills and `AGENTS.md` without automatic startup context across upgrades, and `dandori setup --agent claude --session-hook` to restore it.
- **Remove setup from a project:** run `dandori setup --uninstall --dry-run`, then `dandori setup --uninstall`. User files and your saved account name stay untouched.

## When nothing is ready

Ask your agent to run `dandori prime` or `dandori check --json`. Waiting items list the unmet prerequisite, live child, dependency, or required actor. Never edit stored Markdown files or seals by hand to bypass a refusal.

Next: [Recipes](recipes.md) · [For agents](for-agents.md) · [Command reference](commands.md)
