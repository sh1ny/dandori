---
format: 1
id: "c-26e40107e9036d4616a458a43ccc3716"
kind: "change"
status: "review"
summary: "Set plan and code review rounds independently"
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T12:38:28Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T12:38:37Z","policy":{"level":"high","rank":3,"sources":["trigger:components=yes(medium)","trigger:state=yes(high)","trigger:boundary=yes(high)","trigger:harm=yes(high)","work:involved(medium)","work:complex(high)","work:involved(medium)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"cd33434939af861c3e279767bf42fea1a59dd58ddeb6a05f7a21103d20a975ca"}]}}}
seal: {"metadata":"ac05b740228c17d34b175674c54dcb2c03efe1759284157429ff53de9b43cd69","structure":"98447d1b7a0fe8ae6a18fc59cb68b8e218374f0034092481507264884c37dd2b","Scenario":"a1869e7e9e58a99bf5a7c4c4b9a98961ed6f2ead2ad4dcc0dcfaf1a2d04bad91","Risk":"ef1eca2da5a5e2a1636e2557c7532b2ad9d9df3aa89813344c3c6ba62b6d939d","Work":"6fa436f4c1e82c339932d94453cbd6660a87214d76df817772f1f2d64810709a","Design":"f9fc7207021a6f44ca50ab034d4cb04f2e47ba35ade81ea23e49ec792bfbd51c","Acceptance":"1ffbbba5990aa53e11d19eeb5d323927c1025e0c81526f43f9cce57ba5661e89","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"9bffb85181a208fcb98b42b91fb6fef7f4006afdb07af1212cbe0af3e8bfb25b"}
---
# Set plan and code review rounds independently

## Scenario

A team allows two plan verdicts and one code verdict. A reviewer requests a plan correction, then passes the revision. The author cannot start a third round. If the implementer revises code after its first pass, the owner must assign a different implementer. Editing the workflow midway must not buy another round or invalidate an earlier verdict.

## Risk

Users: Workflow authors, reviewers, implementers and owners reopening work under a different configuration.
Threats: Counting submissions can strand withdrawn work. Reading today's limit can bypass a handoff or invalidate a sealed record.
Scale: One integer per cycle per reviewed item. Use the existing history fold and existing loop budgets.
Good enough: Live commands and offline replay agree on the last allowed verdict and the next legal action. No record migration.

## Work

- involved | Resolve positive plan and code rounds in the workflow loader. Keep step overrides and existing patches working. Update the shipped workflow, bundle and configuration guidance.
- complex | Pin the plan limit at first submission. Count completed verdicts, refuse excess rounds and preserve old histories across reloads for plans and quick changes.
- involved | Apply the pinned code limit to requests and revisions after pass. Verify replay, legacy defaults and owner handoff for stories and quick changes.

## Design

### [triage] Review limits

components: yes | lib/src/workflow_loader.dart:2487 | Workflow compilation, live routing and history replay must agree on both cycles.
state: yes | lib/src/integrity.dart:529 | Plan submission gains sealed evidence. Existing submissions lack it.
concurrency: no | lib/src/engine.dart:3621 | Keep the same guarded write and configuration freshness checks.
boundary: yes | lib/src/workflow_loader.dart:2323 | Workflow authors can set new YAML fields that control owner intervention.
volume: no | lib/src/review.dart:1507 | Count once per verdict in the existing fold. No extra scans or external calls.
harm: yes | lib/src/code_review.dart:2473 | A wrong limit lets the same implementer continue after mandatory handoff.

### [context] What counts today

At 93b0a02 the three code steps repeat roundLimit: 3. Code already pins that value and a release target. Plan review numbers structured reports but has no verdict cap. The plan-returns and code-returns loops also count non-verdict transitions and cannot implement this rule.

### [decisions] One setting per cycle

Add reviewCycles: {plan: {rounds: 3}, code: {rounds: 3}} to the bundled workflow. Each omitted cycle or rounds field defaults independently to three, including when the whole map is absent. Accept only positive integers, reject unknown keys and wrong shapes at their source. Keep the existing step spelling roundLimit as an optional override, even when equal to three. Remove the three literal overrides from the shipped steps. No second spelling.

Keep set patches on steps[id=...].roundLimit usable. The patcher normally requires an existing scalar. Allow insertion only for this exact optional leaf on an existing selected step, validate at compile time, and retain all other path and type checks. A later set wins. Do not silently relax arbitrary missing paths. Regenerate the bundle from the shipped files.

### [modules] Compile once, count in replay

In workflow.dart and workflow_loader.dart resolve each review step's effective limit once. Identify code steps by their existing review bindings, not the presence of roundLimit. Keep mandatory release and reviewer checks. Mark plan review steps explicitly in workflow data, including the legacy plain-verdict step. Recognize existing structured reviewPacket bindings when loading older definitions. A plan override must not require a code roster. Reject overrides on unrelated steps. Do not branch on status, command, skill or kind names.

Use review.dart for plan round state and checks, with workflow-bound submission and verdict hooks in checks.dart. Bind the legacy plain request and pass as verdicts without adding report requirements. Keep engine-owned evidence and exact key validation aligned in engine.dart and integrity.dart. In code_review.dart reuse the first submission policy and one private release predicate for preparation, gated routing and replay. Keep the existing batch and lifetime counters distinct.

### [interactions] At the limit

A complete committed request or pass spends one round regardless of roles, findings or decisions. A preview, refused report, withdrawal, edit, submission or packet read spends none. A final plan request still records the blockers and returns to draft. Refuse another submit with review.round_limit and no write. Stop for owner replanning, not automatic acceptance or a counter reset. A final pass remains valid for normal release or acceptance. Revising it cannot buy another submit. Keep owner drop available.

A final code request enters handoff. A final pass permits finish, but revising that pass also enters handoff. Under the shipped policy only the owner can release to a different implementer. Preserve unresolved findings, global round numbering and the pin; reset only the batch to one. Preserve custom release targets including owner-decision. Keep independent lifetime loop limits.

### [state] Pin separately at the first submission

Record an engine-owned roundLimit on the first plan submit event, separate from change acceptance policy. Allow that key only there. Treat initial bootstrap review without submit as legacy. On the first code submission store the resolved integer in report.policy.roundLimit as today. A quick change pins code only when code review starts. Withdrawals, resubmits, revisions, restarts and reassignments never re-resolve a pin.

For an old first submission without round evidence use three, not the current setting. Preserve existing explicit pins and release targets. For absent legacy code policy use three with the workflow's release binding and retain recorded implementer, roster and rank floors. Do not dereference a missing policy. Reject present malformed pins, inconsistent counters and routes, and new pinned histories beyond the cap. Preserve already recorded unpinned plan history even past three, but permit no new over-limit round. Never rewrite historical bytes or require a new field on an old event.

### [limits] Keep the change bounded

No review depth, reviewer catalog, finding classification, approval, loop budget or new replanning commands. One change, one review group. The twenty-verdict case in test/review_replay_test.dart currently submits a twenty-first time. It needs an explicit limit of at least 21 on a fresh draft before first submission. Preserve its snapshot assertions. This is planner-owned under t-d9ca91fb. Obtain owner agreement before changing that fixture. Do not exempt legacy records from live enforcement to keep the test green.

### [verification] Reopen across configuration changes

Lock test/review_cycle_settings_test.dart, test/plan_round_limit_test.dart and test/code_round_limit_test.dart to the respective generated tasks after acceptance. Use in-memory workflows, history and comparison fixtures. Reopen with higher and lower settings, exercise both release paths and check exact write counts on refusals. Run existing workflow, review replay, guidance and round suites in CI, including bundle parity. Keep the invalid scalar remove and missing release checks in test/code_review_unit_test.dart. A remove operation targets list entries, not scalar fields.

## Acceptance

- Without overrides both cycles allow three verdicts. Changing one cycle leaves the other alone. A step override wins in either direction. Bad values fail compilation. Existing code step patches still work.
- For a two-round plan, withdrawal and invalid reports do not consume a round. A request followed by a pass can be accepted. A second request or revision after the second pass cannot start round three. Refusal leaves history unchanged.
- A settings change before the first verdict or between verdicts does not change an existing cycle. A new cycle uses the new value. Old records without a pin replay as three, including under a different default. Invalid stored limits fail replay.
- With one code round, a request or revision after pass requires owner handoff. The same implementer cannot continue. A replacement starts batch one at global round two with open blockers intact. A pass at the limit still permits finish.

## Open questions

None.

## Notes

Owner item 602. Independent review precedes owner acceptance. Keep the failing tests local until the generated tasks can own them.
