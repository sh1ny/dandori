---
name: dandori-plan
description: Draft and triage a dandori plan or small change before review.
---
Inspect the affected files, callers, and stored data before writing the proposal.

1. Use `change` for scoped work that fits in 1–3 rated `Work` bullets (`simple`, `involved`, or `complex`); use `plan` for larger or multi-story work.
2. Fill every row of `Design#triage` in the declared trigger order with `yes`, `no`, or `unsure`, a nonblank file or `new:` location, and a concrete reason.
3. When all triage answers are `no`, write the light blocks (`context` and `decisions`). When any answer is `yes` or `unsure`, write all full blocks (`context`, `decisions`, `interactions`, `state`, `limits`, and `verification`).
4. Before writing code, name the modules that change or appear, who calls them, the inputs, results, failure and ordering rules callers rely on, where behavior can vary, what stays private, and which observable tests cross each interface. Prefer moving a decision behind one existing interface over making every caller repeat it; add a new seam only for real variation. Use a one-line note in `decisions` for a low change, or a keyed `modules` block for substantial work.
5. Fill all four `Risk` lines (`Users`, `Threats`, `Scale`, and `Good enough`) with concrete statements and keep `Acceptance` verifiable. Submit through the CLI for independent review. A low change below the pinned acceptance minimum releases directly on `pass`; higher risk waits for owner `accept`.
6. If a change grows past three tasks, stop work and promote it: create a draft `plan` naming the full source change ID, reason, remaining work, existing commits, original comparison base, test locks, raises, and unresolved findings in `Design`; ask the owner to drop live tasks and then the change with the successor plan ID in the reason; review and accept the new plan before starting fresh work. Never transfer passes, approvals, or CI evidence automatically.

Short low-risk change example:

```markdown
# Trim blank filter input

## Scenario

`parseFilter` rejects whitespace-only queries instead of matching everything.

## Risk

Users: CLI callers passing `--filter`.
Threats: Unintended unfiltered output on blank input.
Scale: One string per command.
Good enough: Blank and nonblank inputs behave as documented.

## Work

- simple | Reject blank filter strings in `parseFilter` and add unit tests.

## Design

### [triage]
components: no | lib/src/filter.dart:12 | Single parser entry.
state: no | lib/src/filter.dart:12 | Pure function.
concurrency: no | lib/src/filter.dart:12 | Stateless.
boundary: no | lib/src/filter.dart:12 | Existing CLI option.
volume: no | lib/src/filter.dart:12 | Single short string.
harm: no | lib/src/filter.dart:12 | Fails closed with usage error.

### [context]
`parseFilter` currently trims input and returns an empty matcher.

### [decisions]
Keep `parseFilter` as the only entry; it returns an error for blank input, hides trimming, needs no new seam, and parser tests cover blank and nonblank strings.

## Acceptance

- Blank or whitespace-only filters fail with a usage diagnostic; nonblank filters still match.

## Open questions

None.

## Notes

None.
```
