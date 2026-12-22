---
format: 1
id: "c-9160b59944e94fc5e9c14c30ccc87308"
kind: "change"
status: "review"
summary: "Use one edge decision for next-step guidance"
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T14:47:44Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T14:47:52Z","policy":{"level":"medium","rank":2,"sources":["trigger:components=yes(medium)","work:involved(medium)","work:simple(low)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"7164f1a67a8721d1e5f7bdd1eb32dc8c75e1a0cff2b862b7bff852867222e4cb"}]}},"cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"86a8475637affe187ea7d8a31706d2ab5b6469e6761894ee82a6f21ea4d9ca69","structure":"17cd55118ea324fad68033cf9de090518cc5dee855be9d636d6bf7f9d5443e90","Scenario":"8f9b97b292945d221a3207ad75b7fcecbc1310d3947af697ad8ce1eb2acf8049","Risk":"2587f592ce949531e051e66e24b12168d30c8d64eca9c7f2707150a16581ac08","Work":"4bad7e292e878b5c0b3535baed0eb9651c9e797876a7b36d5f2fe4eea4743c31","Design":"fbeb11993953b92d4d9f362283bbfbcef4abda613ac2c24894358b9ef77c1fa0","Acceptance":"c9befa16b58469649aa80d973cf163cac4feb4436d030be7c369199c5cb3629e","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"bb8f50964795df10930a92770dbbb83e989728ce7608396108866b98e800160c"}
---
# Use one edge decision for next-step guidance

## Scenario

An agent sees a queued article under waiting in prime. Show blames a check that threw. Next offers the article and take succeeds. The first edge passed, so the failing check on the second edge should never have run. The same disagreement can send an editor to publish a parent that cannot advance, or tell an agent to stop with open work left.

## Risk

Users: People and agents who choose work or close a parent from CLI guidance.
Threats: A check throws, a gate negates a result, or an earlier edge might pass but needs information the reader lacks. An agent trusts the wrong answer.
Scale: One ordered walk per guidance decision over existing checks and edges. No new store reads or handler calls.
Good enough: Follow the first reachable result, keep unknowns conditional and explain open work without changing execution.

## Work

- involved | Share the snapshot decision across prime, show, next and parent hints. Cover ordered gates, negation, crashes, unknown results and open work. Keep live selection and preview behavior intact.
- simple | Separate active reads from transition checks in both shipped descriptions. Share plain field rendering without changing waiting output. Count calls and check existing output cases.

## Design

### [triage] Where the risk lies

components: yes | lib/src/discovery.dart:799 | Guidance, readiness and shipped descriptions must agree on what was checked.
state: no | lib/src/graph_eval.dart:333 | No write, event, replay or digest change.
concurrency: no | lib/src/engine.dart:1252 | Use the current snapshot and existing preview. No shared state or lock change.
boundary: no | lib/src/modules/default/shipped_modules.dart:92 | No public module API, new permission or handler input.
volume: no | lib/src/discovery.dart:1857 | Replace repeated walks within existing bounds.
harm: no | lib/src/discovery.dart:1633 | Bad advice wastes work or leaves it unfinished. The command still enforces every check.

### [context] What differs on a52d80a

Medium risk, full design. PR 19 reviews 6452205785 and 6452113591: discovery.dart:903 and :962 probe negation only for crashes. At :1600 parent hints skip multiple edges. At :1857 the explanation keeps crashes but loses ordinary failures. Next already selects through evaluateTaskReadiness and selectTransitionEdge with preview enabled. Do not replace that stronger check with a guess.

The earlier unknown case is real for a handler. CheckRegistry.contains sees local checks only. A handler can pass in preview and on the write while guidance walks on to a crash. A truly missing handler fails loading. The shipped terminalConfirm is guard-only (workflow_loader.dart:4061). evaluateGate skips terminal checks. Do not loosen validation or pretend a terminal gate is a supported YAML fixture.

### [decisions] Stop at the first possible winner

Use one internal read-only evaluator for the snapshot question. Follow graph_eval.dart:168 and :394 in source order. Evaluate guards first. Keep terminal and approval flags and existing guard behavior. Only visit edges from the current status. For each gate stop at the first false check and try the next edge. A null snapshot passes a positive check. A returned diagnostic passes a negated check. For negated null use workflow.gate_unmet and the check and gate IDs as in evaluateGate. Catch ModuleCheckFailure separately before inversion. Never guess a throw from a returned rule string. Stop on a reached crash even after earlier misses. Return the first miss if all edges fail.

Stop on a passing edge. If a gate needs a terminal or lacks a local snapshot, keep the edge possible and the action conditional. Do not invoke a handler, prompt or blame a later crash on a path that may not run. A definite ordinary false elsewhere on that edge can still rule it out. A crash after an unknown on the same edge is conditional because the unknown may short circuit. Preserve existing prime conditional modes for multiple edges and negated gates even when their snapshot result is known. Keep terminal routing for reached checks only.

### [modules] One answer per question

In lib/src/discovery.dart take graph, item ID and transition. Return the unmet diagnostic if any, terminal need and conditional flag. Keep the decision private. Use the existing snapshot context with the candidate destination step for gate checks as in evaluateGate. Keep guard context separate. Do not infer missing actor or evidence. Remove probeSnapshotCrash from core/checks.dart once unused. No workflow-specific kind, status, step, command, reviewer or read name in core.

selectNextGuidanceChoice supplies prime and item guidance. buildWaitingParentGuidanceDetails checks its chosen transition after existing eligibility and source checks, including after child writes. _explainNoReadyTask uses the same decision instead of its gate loop and duplicate guard probes. Keep scope, ancestor checks, dependency handling and the existing reason priority. An unmet edge is not ready for another person. Report the open ID and first reason in the guard reason slot. This directly fixes 6452113591 without another feature.

### [interactions] Keep preview and presentation separate

Keep async next selection, handler errors, active destination comparison and loop limits in graph_eval.dart unchanged. That path already calls the real selector. Do not run a snapshot prefilter that can hide a handler error. For a selected item use the shared guidance path. For no selection use the shared snapshot explanation, not a second preview. Keep existing action priority, role, reads, skills, missing-child and parent target selection. Do not change execution or start evaluating unrelated transitions to explain one.

Extract active read construction at discovery.dart:813. Keep closed items empty, command order, option choices and actor metadata. Use it in the choice and directly in _describeDefaultWaitingParent and _describeDefaultPrimeReadReviewers (shipped_modules.dart:92 and :162). Neither description should select transitions again. No cache.

Review 6460857883: route renderItemPlain, renderParentGuidancePlain and prime through appendPlainModuleDescriptions for ordinary fields. Drop its unused formatPlain branch. Dispatch the internal waiting formatter in the parent caller only, in registration order, with the original indent. Pass two more spaces for ordinary parent fields. Keep labels, omissions, escaping, extension order and grouped waiting lines. Only waiting sets the callback and public descriptions cannot. Removing the waiting formatter itself would change output.

### [output] Before and after

- Earlier negated check holds, later check throws: prime and show report waiting or an error. They now offer the action that next and the write already allow.
- Earlier edge may pass but cannot be decided locally: prime and show blame a later crash. They now keep the action conditional without that warning. Next uses the same hint and no longer cites a speculative crash when explaining no selection.
- A negated check fails: guidance can offer a refused action. It now tries the next edge or reports the unmet gate, including in parent prerequisites.
- Multiple parent edges fail or a reached check throws: the child result, waiting and next show an available command. They now mark it unavailable and give the prerequisite.
- Only open work fails ordinary or negated gates: next says all work is closed. It now names the open item and why it cannot start. A filtered query no longer calls that item ready for someone else.
- A later unreachable check asks for a terminal or a gate depends on its destination: guidance can route to the wrong person or edge. It now uses only reachable checks and the actual candidate step.

### [state] Compatibility

No change to the edge a write takes, records, events, digests, replay, check results, exit codes or JSON keys. Keep plain and JSON output wherever guidance already agrees with execution. No new output field, flag, config, public API or generated file. No change to policy, workflow data or the other PR 19 findings. Malicious modules, forged records and hand edits are outside this change.

### [order] Merge this before II and III

Read part II at ec23113e6499ec69e062771b1548995f54279732 and III at e22d05587777536ebdc673f2e9adc8dd61c2244a. Neither is built. II overlaps directly in discovery.dart parent target selection and buildWaitingParentGuidanceDetails, and in shipped_modules.dart descriptions and core/checks.dart registrations. Rebase II, keep its lock priority before evaluation, adapt active reads to its module views and rerun parent, role and lock captures. III touches neighboring missing-child and breakdown decisions in discovery.dart, prime consumers and checks and shipped registrations. No competing edge rule. Rebase III after II and repeat child and guidance captures. If II lands first, port this evaluator to its chosen target and description inputs instead. The owner chooses the order.

### [limits] One PR

Two tasks in one group. One changed capability, next-step guidance. No new capability or spec files. The duplicated regions span 337 lines or 11.6 KB in discovery.dart. Allow 38 KB hand-written diff including deletions and context, 14 KB tests, zero generated and 120 KB records including reviews and locks (c-636a3db5 with two tasks used 84 KB). Total 172 KB, about 70,000 review tokens including context. Stop and report at half again the estimate or if more than three tasks are needed. No new machinery or seam II or III work.

### [verification] Compare advice with action

Use the unlocked test/seam_review_fixes_test.dart and in-memory fixtures. Run through mise run test with that file. Compare the chosen ID, prime bucket, show hint, parent prerequisite and next reason with take or publish status and error rules. Use IDs and check counts, not prose or timing. Cover a handler that passes before a crash without invoking it in snapshot guidance. Count snapshot calls with the shipped descriptions selected. Keep existing seam_guidance and seam_output captures unchanged. Format before locking. Owner acceptance precedes locks. Opus reviews the plan in at most two rounds and code in three. Later rounds cover fixes and their effects. Escalate unresolved blockers to the owner.

## Acceptance

- A matching negation before a crash agrees with take and next in prime and show. Neither a skipped edge nor a shipped description runs the check again. A possible handler edge stays conditional until preview or execution decides it.
- An ordinary miss falls through, a reached crash stops even under negation, and a failed negation cannot win. For sole open work next returns success, null item and the open ID with the first unmet reason or reached crash. Existing reason priorities remain.
- Closing the last child succeeds. A first-edge crash before a passing parent fallback produces a prerequisite on the write and in waiting and next. The parent command fails with modules.check_failed and does not advance.
- Prime checks a live candidate once per decision. Waiting descriptions do not evaluate unrelated actions. Shared plain rendering preserves existing output including waiting details. All compatibility and scope limits above hold.

## Open questions

None.

## Notes

Owner item 607. Independent review precedes owner acceptance. Do not release or lock tests during planning.
