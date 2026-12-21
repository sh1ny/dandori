---
format: 1
id: "c-1e159a639bf3432c2b1359c9e8e882e0"
kind: "change"
status: "review"
summary: "Set verdict limits by named workflow cycle"
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:08:14Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:10:19Z","policy":{"level":"high","rank":3,"sources":["trigger:components=yes(medium)","trigger:state=yes(high)","trigger:boundary=yes(high)","trigger:harm=yes(high)","work:involved(medium)","work:complex(high)","work:involved(medium)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"cd33434939af861c3e279767bf42fea1a59dd58ddeb6a05f7a21103d20a975ca"}]}}}
seal: {"metadata":"b706b0b9deae68028970e044a33d95cfc3591ef96c63170b3f3561d530845376","structure":"7f53903e03e13b569bfe6ca5ba4def67120be35365e28b2906e008c295faca9a","Scenario":"b610b1531eab6b577a570bd65728bf55d7af7d104d7bf7b7248a2a368547225c","Risk":"ceebb41cb2322f8d54cf2d6495dec2c7f936efed37b44b519cc4887dde4fbddf","Work":"a4e6c225bb02db6c2ff62fca268b353a679faa42375263bc040233f563386699","Design":"55c45e6fac21472d78a4baef379920262fbdfbd3f14bb290316554a9293b8bb7","Acceptance":"5f7cc49734b5ae8f636f7560b2c8b1f3c471cdb7269c00e98f1171bcde8c4d47","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"d61bd4d9f160a3d106e6dde3e5ab2b2fa3cb0a3f91e1ffe90434575f04a07c6c"}
---
# Set verdict limits by named workflow cycle

## Scenario

A team allows two plan verdicts and one code verdict. A reviewer requests a plan correction and passes the revision. That pass counts. Revising the code after its first pass requires a different implementer. An editorial workflow can set its own limit without using either cycle name or a built-in packet reader.

## Risk

Users: Workflow authors, reviewers, owners and implementers reopening stored work.
Threats: Reading a new setting mid-cycle can bypass handoff or invalidate old work. Counting submissions penalizes withdrawals.
Scale: One policy per cycle per record, folded with existing history. No additional Git reads.
Good enough: Live routing and replay agree on every verdict and preserve valid older histories without rewriting them.

## Work

- involved | Resolve named cycles and step overrides from workflow data. Validate the schema and generic patches. Update the shipped workflow, generated bundle and configuration guidance.
- complex | Pin plan policy in declared evidence. Count verdicts for plans and quick changes, preserve unpinned histories and refuse excess submissions.
- involved | Enforce the pinned code policy for stories and quick changes. Keep final passes usable, require owner handoff for further fixes and verify replay across settings changes.

## Design

### [triage] Review limits

components: yes | lib/src/workflow_loader.dart:2487 | Workflow compilation, live checks and replay share one effective policy.
state: yes | lib/src/integrity.dart:529 | Old submissions lack the new evidence.
concurrency: no | lib/src/engine.dart:3621 | Keep the guarded commit and configuration checks.
boundary: yes | lib/workflows/default.yaml:1 | A workflow author controls limits and release routing.
volume: no | lib/src/review.dart:1507 | Fold complete verdicts once with the existing history.
harm: yes | lib/src/code_review.dart:2473 | A wrong count can let the same implementer bypass handoff.

### [context] Replace the closed cycle model

This replaces c-26e40107e9036d4616a458a43ccc3716. PR 16 reviews 6440769542 and 6440838034 found that the plan and cd5c36d hard-coded the default workflow. Undo that implementation, keeping the task history. Start from the behavior at 93b0a02. No prior approval, verdict or CI result transfers. The three introduced suites retire with the dropped tasks. Leave the existing locked review_replay_test.dart unchanged, including its explicit budget of 21.

### [decisions] Declare every cycle

reviewCycles is an open map keyed by workflow-defined IDs. The shipped YAML declares plan and code, each with rounds: 3 and legacyRounds: 3. Every participating step explicitly names its cycle with cycle: <id>, including old formats. No implicit cycle, packet-name inference or built-in numeric fallback. Workflows without review need no map. A step opts in with cycle. Bindings that require a cycle must validate its presence. Existing workflow authors must add explicit bindings before loading.

Resolve step.roundLimit before cycle.rounds. Require a known cycle, a positive effective integer and a positive legacyRounds for each referenced cycle. Reject invalid supplied values even when shadowed, unknown inner keys, wrong shapes and overrides without cycle. Preserve reviewer and release validation where those bindings apply. A cycle alone requires neither. Do not copy StepSpec field by field.

### [modules] Keep policy with the workflow

The workflow loader resolves references once. The patcher may set an absent optional scalar leaf declared by the schema on an existing selected object. Retain all other path, selector and type checks. Later sets win. No roundLimit path exception. Remove shipped step overrides and regenerate the bundle. Keep all default IDs, settings and bindings in workflow data, skills or plugins. No new default kind, step, status, command, reader, reviewer or skill names in lib/src outside the generated bundle.

Use the existing check and structured evidence interfaces. Workflow-bound checks read the resolved step policy, prepare evidence and fold verdicts for live and replay callers. Declare cyclePolicy in YAML, written by the submission check, not by callers. Do not add a special event key to engine.dart or integrity.dart. Bind plain legacy passes and requests without demanding new reports. Keep one code release predicate across preparation, gates and replay. No new dispatch by default names.

### [interactions] At the limit

A complete committed request or pass spends one round regardless of roles, decisions or findings. Reads, previews, refused reports, edits, withdrawals and submissions spend none. A final plan request preserves blockers and returns to draft. A final pass still allows release or acceptance. After either, another submit from draft fails with review.round_limit without a write. The owner can still drop the work.

A final code request or revision after the final pass routes to handoff under the shipped policy. That pass still allows finish. Only the owner can assign a different implementer. Keep open blockers and global numbering. Restart only the batch at one. Respect custom release targets including owner decision and keep lifetime loop guards independent.

### [state] Pin independently

On the first plan submission store cyclePolicy.roundLimit separately from any proposal risk policy. Only that submission can carry the pin. For code keep report.policy.roundLimit and the release target at first code submission. Withdrawals, restarts, reassignment, revisions and later settings changes never replace a pin. Reject malformed pins, inconsistent routes or counters and pinned histories past their budget.

An unpinned first submission or bootstrap review uses the bound cycle's legacyRounds, never current rounds or a step override. Preserve explicit old release targets. For missing code policy use the workflow release binding and retain recorded implementer, roster and rank floors. Accept already stored unpinned plan histories beyond the legacy budget but refuse a new over-limit submit. Do not rewrite old events.

### [limits] One review group

Three tasks. No new commands, changes to test approvals, new review roles, depth controls, loop budgets or general extraction of existing checks. No change to the default workflow's acceptance threshold.

### [verification] Review before release

Use test/named_cycles_test.dart, test/cycle_verdict_test.dart and test/cycle_handoff_test.dart in Work order. Lock only after acceptance against the new tasks. Exercise a self-contained editorial workflow and in-memory records with fixed clocks. Check rule IDs and writes on refusal. Run targeted workflow, replay, review, handoff and bundle parity tests. Keep the existing missing-release and scalar-remove checks.

## Acceptance

- A named editorial cycle resolves without default names. Missing limits, unknown cycle references, invalid values and overrides on unrelated steps fail to load. Step overrides win above and below cycle settings. Existing step patches still work.
- Both shipped cycles allow three verdicts. Changing either leaves the other unchanged. A quick change pins each separately. Reloading higher or lower settings does not change pins. Legacy fallback comes from workflow data.
- Withdrawals and invalid reports spend nothing. A request followed by a pass uses two rounds. Revising the last pass or receiving the last request cannot buy a further submission. An unpinned four-verdict history still passes check but a new submit fails without a write.
- A single code verdict across several roles consumes one round. The final pass permits finish. Further fixes require owner reassignment to a different implementer, preserving blockers and lifetime count. Replay rejects forged limits and counters.

## Open questions

None.

## Notes

Owner item 602. Independent review precedes owner acceptance.
