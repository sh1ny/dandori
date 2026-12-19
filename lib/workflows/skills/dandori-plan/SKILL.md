---
name: dandori-plan
description: Draft and triage a dandori plan before review.
---
Inspect the affected files, callers, and stored data before writing the proposal.

1. Fill every row of `Design#triage` in the declared trigger order with `yes`, `no`, or `unsure`, a nonblank file or `new:` location, and a concrete reason.
2. When all answers are `no`, write the light blocks (`context` and `decisions`). When any answer is `yes` or `unsure`, write all full blocks (`context`, `decisions`, `interactions`, `state`, `limits`, and `verification`).
3. Fill all four `Risk` lines (`Users`, `Threats`, `Scale`, and `Good enough`) with concrete statements.
4. Keep acceptance criteria verifiable and submit the plan through the CLI once ready for independent review.
