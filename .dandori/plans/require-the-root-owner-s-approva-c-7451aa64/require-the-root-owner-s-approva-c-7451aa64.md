---
format: 1
id: "c-7451aa64ad439e4b6d79d982ce531ee5"
kind: "change"
status: "draft"
summary: "Require the root owner's approval and support roots without an owner"
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T21:49:50Z"}
seal: {"metadata":"93a3ed9fc1b01b4cc3e5cd0e694d57e63190003786eba6b4d78a7ab199335a1c","structure":"3a203acee622f52760e85a4f9e02c37899679d289b3d742673bb6c99038c97bc","Scenario":"1cb8c0c0842139face41fd0c7ca82e10a46a24861bbedd6cc680eb7e412ca541","Risk":"663b7404c2acf7131839c814094af919a5728130d1dd3042b0ef5c89b4517876","Work":"d0565172848aaf44cf1dd76ad044dfcfa1a8afb836a78c500eb83086d91e4300","Design":"ba07118e110fd65f6130e16a32b4958c5ef345b0ef7332bb210636efaff1a58c","Acceptance":"8a10e307aa76fb3fa1dbaf8c25defb403f317bf570771ecd615a815f9fd03a27","Open questions":"11aa7fed2186819108f480e58cca49bdbac80a473c2241426c9354e9f55520b8","Notes":"b97e5feeece5dcead058f1a8305885e77167cddf0316ef52fe7ca507afa3e184"}
---
# Require the root owner's approval and support roots without an owner

## Scenario

A custom workflow lets a child have its own owner. Alex owns the root and Casey owns the child. A step on the child needs an approval but sets no approvalPurpose. At d797516 the approval request and the saved receipt name Casey, or nobody when the child has no owner. The root owner is the one who has to approve.

A second custom workflow sets hasOwner: false on a root kind. create, list and check work there. show, next, prime, replace, import and every step end with a type error, even for a role that any person may use.

## Risk

Users: Authors of custom workflows with approvals or ownerless roots, and the people who run them.
Threats: A child's own owner approves where the root owner has to. Old history stops replaying. Live commands and check disagree about who may act. A command crashes where it should refuse.
Scale: A constant number of field reads per decision. No new store reads or provider calls.
Good enough: The root owner is named and required, old receipts still replay, and ownerless roots work or refuse with a code.

## Work

- involved | Name and require the root owner in approvals without a purpose, and keep old receipts valid. Meet the Acceptance bullets marked Approval, plus Both.
- involved | Let commands work under a root without an owner and refuse steps nobody can run. Meet the Acceptance bullets marked Ownerless, plus Both.

## Design

### [triage] Medium risk

components: yes | lib/src/approval.dart:54 | Requests, live approvals, replay and guidance must agree on one owner.
state: no | lib/src/approval.dart:333 | Same receipt fields. Replay accepts one more owner value and still accepts the old one.
concurrency: no | lib/src/engine.dart:3015 | Same snapshot, lock and commit path.
boundary: yes | lib/src/engine.dart:1101 | An external approval provider receives the root owner instead of the child's owner.
volume: no | lib/src/graph.dart:48 | Two map lookups per decision.
harm: yes | lib/src/approval.dart:54 | The wrong owner value can let the wrong person approve a step.

### [context] Confirmed causes

Both causes were reproduced on d797516 with live commands.

- buildApprovalSubject (approval.dart:54) copies the owner field of the record itself. validateApprovalReplay (near :333) compares with that same field. For an external approval, engine.dart:3648 already requires the reply to name the root owner, so a reply from the child's owner is refused today.
- GraphSnapshot.effectiveOwnerOf (graph.dart:50) casts a missing owner to String. effectiveAssigneeOf (:58) uses a null assertion. next crashes there too. checkActorRole in integrity.dart already accepts a null owner and refuses it as states.actor.

### [interactions] What must hold

1. A new approval without a purpose names the root owner.
2. The child's own owner cannot take the root owner's place.
3. Every receipt that replays on main still replays.
4. Under an ownerless root, roles that need no owner work. Owner steps are refused with a code. Nothing crashes.
5. Live commands, guidance, check and replay give the same answer.
6. Default workflow output, digests, history and replay do not change. Transitions with an approvalPurpose do not change.

### [decisions] Task 1, one owner lookup

In buildApprovalSubject use graph.effectiveOwnerOf(id) when the transition has no approvalPurpose. Keep the record's own field when it has one. approval-request, terminal receipts and external receipts all use this builder, so no caller needs its own rule.

In validateApprovalReplay change only the branch without a purpose. Accept a subject owner equal to the root owner or equal to the record's own owner field. While the root is not loaded yet (awaitingRoot), accept any string and let the later pass with the root decide, as PR 21 does for roles. All other subject checks stay.

### [state] Which old receipts stay valid

The old owner stays valid only in a saved receipt on a child, for a transition without an approvalPurpose, when the subject names exactly the child's own owner, or null when the child has none. Every other check on the receipt still applies. On a root both values are the same.

The stored value tells old from new. If the subject's owner differs from the root owner, the receipt was written before this change, because the only builder of live subjects now writes the root owner. If the two owners are the same person, old and new receipts are identical and both are right. No field or format version is needed.

A new approval cannot use the old rule. Live commands build the subject from the graph and never read one from the caller. An external reply must match that subject exactly and name the root owner. The replay rule reads saved events only.

Dandori does not store a pending approval. It saves the receipt in the same write as the step. A decision that a provider holds for the old subject no longer matches after the upgrade. The step is refused with approval.rejected and nothing is written. The root owner runs approval-request again and decides on the new subject.

### [modules] Task 2, option (a)

This block and Work item 2 are one unit. If the owner picks (b), replace both.

- Make effectiveOwnerOf and effectiveAssigneeOf in graph.dart return String?. checkActorRole then refuses live commands exactly as check does.
- Add one method on GraphSnapshot that says why nobody can run a transition. It returns a states.actor diagnostic when the role's identity is root-owner and the root has no owner, when the identity is effective-assignee and the item has no assignee, no owner of its own and no root owner, or when the transition has approvals and the root has no owner. Decide by ActorIdentity and approvals only. Name no kind, step or role.
- Call it from the snapshot decision in discovery.dart, which show, prime and parent hints share, and from evaluateTaskReadiness in graph_eval.dart, which next uses. Call it in engine.dart before approval-request builds a subject, and before a live approval prompts or calls a provider.
- For a suggested person, creator-or-owner falls back to the creator. Other roles show their placeholder. prime does the same in _routeViableTransition.
- An item with no effective assignee is not assigned to somebody else. The three person filters in discovery.dart share one helper for this. Plain show prints Assignee: none.
- Update docs/workflow-reference.md:105, which says most commands do not support such a root.

### [output] Before and after, custom workflows only

- approval-request on a child without a purpose. Before, subject.owner is the child's owner or null. After, it is the root owner. The digest of that subject changes with it.
- The saved receipt of such a step. Same change.
- An unused external decision for the old subject. Before, accepted if the root owner gave it. After, approval.rejected with exit 1.
- show, next, prime, replace, import and steps under an ownerless root. Before, a type error. After, a normal result, or states.actor with exit 1 for a write that nobody or somebody else may do.
- prime and show for a step nobody can run. Before, a type error. After, prime lists the item as waiting with diagnostic code states.actor and show suggests no command. next returns no item when only such steps are left.
- JSON assignee is null and plain output says none when an item has no effective assignee. Before, a type error.

### [verification] Tests and replay

Extend test/seam_role_owner_test.dart. No finished task has locked it. Fixtures come from the press workflow in test/support. Assert codes, JSON fields and exit codes only.

- Two approval cases, child with its own owner and child without. Each checks approval-request, a terminal and an external approval, the refusal of the child's owner, a decision for the old subject, and check on the result. Each then rewrites the receipt to the old owner, runs check and takes the next step. A receipt that names a third person fails with history.approval_subject.
- One table over all six identities and six actors under an ownerless root. It runs a root step, a child step, replace and import, then show, next and prime with and without a person. Every accepted write must pass check.
- Approvals under an ownerless root are refused before any prompt or provider call.

A throwaway prototype of this design, without the rule in Open questions item 2, passed these tests and seven neighbouring suites. All nine new tests fail on d797516, two on the owner value and seven on the type error.

Run mise run compare-replay between main and the branch. It must report zero differences. Run the full suite only on CI.

### [limits] Scope

Defend against: a child's own owner approving for the root owner, old receipts that stop replaying, live commands and check disagreeing, and crashes in place of refusals.

Not building: roles, settings, flags, record fields, store formats, a way to add an owner to an ownerless root, other follow-ups, or anything from seam parts II and III.

Out of scope: forged records, hand-edited stores and malicious modules.

Known limits: under an ownerless root, a step with approvals can never run, whatever its role. On a root record, a step whose role is not owner can still be approved at a terminal by whoever has that role, as on main.

### [overlap] Merge order

Product files here are approval.dart, graph.dart, engine.dart, discovery.dart, graph_eval.dart and prime.dart in lib/src, plus docs/workflow-reference.md and test/seam_role_owner_test.dart.

- Seam part II PR B, branch feat/workflow-seam-part-2b at 0a5fdf8, has only its plan so far. It plans edits at graph.dart:654, graph_eval.dart:838, engine.dart:1265 and discovery.dart:1793. Its plan leaves both of these bugs to this change and asks to recheck these paths. The closest spots are graph_eval.dart:838, where this change adds a refusal after the guards, and discovery.dart:1793, close to the person filters. Expect small text conflicts and no conflict in behaviour.
- Seam part III, PR 22 at e22d055, has only its plan so far. It plans work in graph.dart, engine.dart and prime.dart on release and child batches. No shared lines expected.

The second to merge rebases, keeps the null checks and the shared refusal in any code it moved, and runs test/seam_role_owner_test.dart and compare-replay again. For .dandori/INDEX.md it resolves the records first, runs mise run cli -- reindex, stages the result and runs mise run cli -- check. Never merge index text by hand.

### [size] One PR

Two tasks in one group. No new capability, one existing one changes, who may approve and act. The prototype adds about 4 KB of product code in six files and 10 KB of tests. Allow 1 KB for docs and 60 KB for records and the index through closure. No generated code. About 75 KB in all and 35,000 review tokens with nearby source. Stop and report if it grows by half.

## Acceptance

- Approval: without an approvalPurpose, approval-request, terminal receipts and external receipts on a child name the root owner, whether or not the child has its own owner. The child's owner is refused as approver on an owner step and in an external reply.
- Approval: receipts saved under the child's own owner, or null, still pass check and the item can go on. Any other owner that is not the root owner fails with history.approval_subject. No live command can save an old-style receipt. A decision for the old subject is refused with approval.rejected and writes nothing.
- Approval: requests, receipts and replay of transitions with an approvalPurpose do not change.
- Ownerless: show, next, prime, replace, import and steps on the root and its children do not crash. any, creator-pair, direct-person and the creator under creator-or-owner work, and check accepts the result. Everyone else gets states.actor.
- Ownerless: root-owner steps, effective-assignee steps without any assignee, and steps with approvals are refused with states.actor, before any prompt or provider call. prime, show and next do not suggest them. Suggested commands contain no null.
- Ownerless: an unassigned item is not filtered out by person. Plain output says none. docs/workflow-reference.md describes the new behaviour.
- Both: outputs change only as listed in Design#output. The tests in Design#verification pass. compare-replay shows zero differences against main. The default workflow's commands, permissions, agent JSON, digests and history do not change.
- Both: core names no default kind, step, status, purpose, reviewer or setting. Nothing from the lists in Design#limits is added. Overlap and size are checked against Design#overlap and Design#size before shipping.

## Open questions

- [blocking] Owner's choice: what should a root without an owner do? (a) Roles that need no owner work and other steps are refused, as drafted. (b) The workflow is refused when it loads. With (b), stores where create, check and list work today become unreadable, and no command can add an owner.
- [blocking] Owner's choice: who may type a terminal approval on a child when the step's role is any or assignee? On main anyone with that role may, including the child's owner. (A) Require the root owner, recommended. A step whose assignee is not the root owner then can no longer be approved at a terminal. (B) Keep it, and only correct the recorded owner. The draft does not settle this yet.

## Notes

Fixes both known limits of PR 21, from its reviews 6474017062 and 6479962154. Do not submit this record until both open questions are answered.
