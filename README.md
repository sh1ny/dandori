# Dandori

Dandori is a local CLI that tracks plans, reviews, and tasks in Markdown under `.dandori/`. It briefs your agent on live work and workflow rules, keeps independent review separate from authorship, and reserves plan acceptance for you at a terminal.

## Install

Build `dandori` from source and put it on `PATH`. See [Install Dandori](docs/install.md).

## What you say to your agent

Once `dandori` is on `PATH`, talk to your agent in plain language.

| What you say | What comes back | What you decide |
| --- | --- | --- |
| "Set up Dandori here." | A preview of the skills, `AGENTS.md` block, and local files Dandori will add, plus a prompt for your name. | Whether to apply setup, which agent targets to configure, and what name to save for your account. |
| "Plan X." | A draft plan in `.dandori/` with sections for why, what, risk, design, and acceptance. | Whether the scope and design match what you want before review. |
| "Review the plan." | An independent reviewer reads the review packet and returns either blocking findings or a pass with advice. | Whether to address advice or revise the plan. |
| "I accept." | The agent runs `dandori approval-request` and hands you the exact `dandori accept` command. | You run `dandori accept` yourself in a terminal and type the confirmation. The agent never accepts for you. |
| "What's next?" | A briefing from `dandori prime` listing agent work, person-only decisions, and waiting items. | Which item to work on next or which decision to make. |

## Guides

- [Install Dandori](docs/install.md)
- [First run](docs/first-run.md)
- [Everyday use](docs/usage.md)
- [For agents](docs/for-agents.md)
- [All documentation](docs/index.md)
