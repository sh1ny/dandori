---
format: 1
id: "c-7451aa64ad439e4b6d79d982ce531ee5"
kind: "change"
status: "review"
summary: "Require the root owner's approval and support roots without an owner"
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T21:49:50Z"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T23:20:54Z","section":"Design"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T23:20:59Z","section":"Acceptance"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T23:21:06Z","section":"Work"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T23:21:11Z","section":"Notes"}
  - {"action":"edit","to":"draft","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T23:21:16Z","section":"Open questions"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T23:21:36Z","policy":{"level":"high","rank":3,"sources":["trigger:components=yes(medium)","trigger:boundary=yes(high)","trigger:harm=yes(high)","work:involved(medium)","work:involved(medium)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"7164f1a67a8721d1e5f7bdd1eb32dc8c75e1a0cff2b862b7bff852867222e4cb"}]}},"cyclePolicy":{"roundLimit":3}}
seal: {"metadata":"592f079c8fe93206330bd7a87294c15a00195e000d6eb43c82a8828b783e95f5","structure":"2d199bc86183f539a5d22b8d757da4feeee899f2b6d9ed102090db0b335b4787","Scenario":"1cb8c0c0842139face41fd0c7ca82e10a46a24861bbedd6cc680eb7e412ca541","Risk":"663b7404c2acf7131839c814094af919a5728130d1dd3042b0ef5c89b4517876","Work":"b02519b17d7d3b8522219b0f8364beb7b4487ee55459d51537e498c50686e1a4","Design":"d58b6771e61df287ddc9aa65ecfeabb2ed1b9ee7f5c35a1bf459259bd2bc2dd0","Acceptance":"f37f838d40327ea2c8593fe5ccd8568489806e338838df4b4af8094a5d2c56c5","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"450904f0321921f0b5bb131515d0d1967c4a19ad03f0c7544f3bc7c2258a5c72"}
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

- involved | Name and require the root owner in approvals without a purpose, also at a terminal on a child. Keep old receipts valid. Meet the Acceptance bullets marked Approval, plus Both.
- involved | Let commands work under a root without an owner and refuse steps nobody can run. Meet the Acceptance bullets marked Ownerless, plus Both.

## Design

### [triage] Medium risk

components: yes | lib/src/approval.dart:54 | Requests, live approvals, replay and guidance must agree on one owner.
state: no | lib/src/approval.dart:333 | Same receipt fields. Replay accepts one more owner value and still accepts the old one.
concurrency: no | lib/src/engine.dart:3015 | Same snapshot, lock and commit path.
boundary: yes | lib/src/engine.dart:1101 | An external approval provider receives the root owner instead of the child's owner.
volume: no | lib/src/graph.dart:48 | Two map lookups per decision.
harm: yes | lib/src/approval.dart:54 | On main the child's owner can approve a step alone at a terminal.

### [context] Confirmed causes

Both causes were reproduced on d797516 with live commands.

- buildApprovalSubject (approval.dart:54) copies the owner field of the record itself. validateApprovalReplay (near :333) compares with that same field. For an external approval, engine.dart:3648 already requires the reply to name the root owner, so a reply from the child's owner is refused today. At a terminal nothing compares the person with the owner. With role any or assignee, the child's owner can approve alone.
- GraphSnapshot.effectiveOwnerOf (graph.dart:50) casts a missing owner to String. effectiveAssigneeOf (:58) uses a null assertion. next crashes there too. checkActorRole in integrity.dart already accepts a null owner and refuses it as states.actor.

### [interactions] What must hold

1. A new approval without a purpose names the root owner.
2. On a child, only the root owner can give such an approval, at a terminal or through a provider.
3. Every receipt that replays on main still replays.
4. Under an ownerless root, roles that need no owner work. Owner steps are refused with a code. Nothing crashes.
5. Live commands and guidance give the same answer. check accepts every result of a live command. It also accepts old receipts that no live command can write any more.
6. Default workflow output, digests, history and replay do not change. Transitions with an approvalPurpose do not change.

### [decisions] Task 1, the root owner approves

In buildApprovalSubject use graph.effectiveOwnerOf(id) when the transition has no approvalPurpose. Keep the record's own field when it has one. approval-request, terminal receipts and external receipts all use this builder, so no caller needs its own rule.

Add a terminal rule for children, decided by the owner on 2026-12-24. When a transition has no approvalPurpose, uses the terminal channel and the record is not a root, the person must be the root owner. engine.dart checks this after the role preconditions and before any prompt. Anyone else who has the role gets approval.rejected with field person, and nothing is written. People without the role keep the role refusal. The role still applies, so an agent may act for the root owner where the role allows agents. The prompt and the text to type do not change.

Put the question "who may approve this at a terminal" in one method on GraphSnapshot. It returns the root owner, or null when the role alone decides. The live check and guidance both use it.

- Roles any and direct-person name the root owner in show, next and prime instead of a placeholder or the viewer.
- creator-or-owner already names the root owner. The creator is refused at a terminal unless they are the root owner.
- effective-assignee and creator-pair name one fixed person. When that person is not the root owner, nobody can use the terminal channel. If the step has another channel, guidance names the fixed person, does not ask for a terminal and points to approval-request. If the terminal is the only channel, nobody can run the step.

Add one method on GraphSnapshot that says why nobody can run a transition. It returns a states.actor diagnostic or null. In this task it covers the last case above. Task 2 adds the cases without an owner. Decide by ActorIdentity and approvals only. Name no kind, step or role. Call it from the snapshot decision in discovery.dart, which show, prime and parent hints share, and from evaluateTaskReadiness in graph_eval.dart, which next uses. Both call it before their guard checks. Call it in engine.dart before approval-request builds a subject, and after the terminal rule on a live approval. When it returns a diagnostic, show prints only the reason and omits the command, and a parent hint is left out.

In validateApprovalReplay change only the branch without a purpose. Accept a subject owner equal to the root owner or equal to the record's own owner field. While the root is not loaded yet (awaitingRoot), accept any string and let the later pass with the root decide, as PR 21 does for roles. All other subject checks stay.

### [state] Which old receipts stay valid

The old owner stays valid only in a saved receipt on a child, for a transition without an approvalPurpose, when the subject names exactly the child's own owner, or null when the child has none. Every other check on the receipt still applies. On a root both values are the same.

The stored value tells old from new. If the subject's owner differs from the root owner, the receipt was written before this change, because the only builder of live subjects now writes the root owner. If the two owners are the same person, old and new receipts are identical and both are right. No field or format version is needed.

A new approval cannot use the old rule. Live commands build the subject from the graph and never read one from the caller. An external reply must match that subject exactly and name the root owner. The replay rule reads saved events only.

Replay does not compare the person with the owner on these receipts. On main another person could type the approval, and such a receipt can already name the root owner. It cannot be told apart from what is stored, so check keeps accepting it. The terminal rule is live only. This leaves no gap for a new approval, because every live terminal approval passes the rule first.

Dandori does not store a pending approval. It saves the receipt in the same write as the step. A decision that a provider holds for the old subject no longer matches after the upgrade. The step is refused with approval.rejected and nothing is written. The root owner runs approval-request again and decides on the new subject.

### [modules] Task 2, roots without an owner

The owner decided on 2026-12-24 that such a root works for roles that need no owner.

- Make effectiveOwnerOf and effectiveAssigneeOf in graph.dart return String?. checkActorRole then refuses live commands exactly as check does.
- Extend the method from Task 1. Return states.actor when the identity is root-owner and the root has no owner, when it is effective-assignee and the item has no assignee, no owner of its own and no root owner, or when the transition has approvals and the root has no owner. All callers from Task 1 then refuse these steps too, before a prompt or a provider call.
- For a suggested person, creator-or-owner falls back to the creator. Other roles show their placeholder. prime does the same in _routeViableTransition.
- An item with no effective assignee is not assigned to somebody else. The three person filters in discovery.dart share one helper for this. Plain show prints Assignee: none.
- Update docs/workflow-reference.md:105, which says most commands do not support such a root. Task 1 states the terminal rule in the approval part of docs/commands.md (near :110) and docs/workflow-reference.md (near :256).

### [output] Before and after, custom workflows only

- approval-request on a child without a purpose. Before, subject.owner is the child's owner or null. After, it is the root owner. The digest of that subject changes with it.
- The saved receipt of such a step. Same change.
- An unused external decision for the old subject. Before, accepted if the root owner gave it. After, approval.rejected with exit 1.
- A terminal approval on a child by somebody other than the root owner, who has the role. Before, accepted. After, approval.rejected with exit 1.
- show, next and prime for a terminal approval on a child with role any or direct-person. Before, the person is a placeholder or the viewer. After, it is the root owner.
- The same for effective-assignee or creator-pair when that person is not the root owner. With another channel, terminal changes from true to false and the text no longer asks for a terminal. With only the terminal, the step is handled as one nobody can run, see below. approval-request, which returned a subject before, is refused with states.actor.
- show, next, prime, replace, import and steps under an ownerless root. Before, a type error. After, a normal result, or states.actor with exit 1 for a write that nobody or somebody else may do.
- show, prime and next for a step nobody can run. Before, a type error under an ownerless root, or a command under a root with an owner. After, show prints the reason and has no command field, and prime does not suggest the step. If prime has nothing else for the item, it lists it as waiting with diagnostic code states.actor. next returns no item when only such steps are left, and leaves out a parent whose next step nobody can run.
- JSON assignee is null and plain output says none when an item has no effective assignee. Before, a type error.

### [verification] Tests and replay

Extend test/seam_role_owner_test.dart and update test/seam_role_text_test.dart. No finished task has locked either. Fixtures come from the press workflow in test/support. New tests assert codes, JSON fields and exit codes only. The existing hint table compares product output, not documents.

- Two approval cases, child with its own owner and child without. Each checks approval-request, a terminal and an external approval, the refusal of the child's owner, a decision for the old subject, and check on the result. Each then rewrites the receipt to the old owner, runs check and takes the next step. A receipt that names a third person fails with history.approval_subject.
- One table for roles any and assignee with six actors on a child with its own owner. Only the root owner can approve at a terminal, and only when the role allows it. Refusals come before the prompt. show and prime name a person the command accepts. The child's owner can still run the step on the root owner's external decision. A receipt the child's owner typed at a terminal, naming either owner, passes check and the item goes on.
- A terminal-only step whose assignee is not the root owner is refused for both people, and show, prime, next and approval-request do not offer it. It works when the root owner is the assignee.
- The terminal hints in seam_role_text_test.dart name the root owner for every identity.
- One table over all six identities and six actors under an ownerless root. It runs a root step, a child step, replace and import, then show, next and prime with and without a person. Every accepted write must pass check.
- Approvals under an ownerless root are refused before any prompt or provider call. next leaves out a parent whose step needs the missing owner, and show has no command for it.

A throwaway prototype of this design passed these tests and six neighbouring suites. On d797516, 18 cases fail. Two fail on the owner value, eight on the type error, three on a terminal approval that main accepts and five on the person named in a hint.

Run mise run compare-replay between main and the branch. It must report zero differences. Run the full suite only on CI.

### [limits] Scope

Defend against: a child's own owner approving for the root owner, old receipts that stop replaying, live commands and check disagreeing, and crashes in place of refusals.

Not building: roles, settings, flags, record fields, store formats, a way to add an owner to an ownerless root, other follow-ups, or anything from seam parts II and III.

Out of scope: forged records, hand-edited stores and malicious modules.

Known limits: under an ownerless root, a step with approvals can never run, whatever its role. On a root record, a step without an approvalPurpose can still be approved at a terminal by whoever has its role, as on main. A transition with an approvalPurpose on a child still puts the child's own owner in approval-request, as on main.

### [overlap] Merge order

Product files here are approval.dart, graph.dart, engine.dart, discovery.dart, graph_eval.dart and prime.dart in lib/src, plus docs/workflow-reference.md, docs/commands.md, test/seam_role_owner_test.dart and test/seam_role_text_test.dart.

- Seam part II PR B, branch feat/workflow-seam-part-2b at e55df7c, has an accepted plan and no product code yet. It rewrites the parent target choice at discovery.dart:1793 and the lock check at graph.dart:654. It keeps ready next unchanged. Its plan leaves both of these bugs to this change and asks to recheck these paths. The closest spot is buildWaitingParentGuidanceDetails, right after the parent target choice, where this change leaves out a parent nobody can advance. Expect small text conflicts and no conflict in behaviour.
- Seam part III, PR 22 at e22d055, has only its plan so far. It plans work in graph.dart, engine.dart and prime.dart on release and child batches. No shared lines expected.

The second to merge rebases, keeps the null checks and the shared refusal in any code it moved, and runs both changed test files and compare-replay again. For .dandori/INDEX.md it resolves the records first, runs mise run cli -- reindex, stages the result and runs mise run cli -- check. Never merge index text by hand.

### [size] One PR

Two tasks in one group. No new capability, one existing one changes, who may approve and act. The prototype adds about 7 KB of product code in six files and 18 KB of tests. Allow 1 KB for docs and 65 KB for records and the index through closure. No generated code. About 90 KB in all and 40,000 review tokens with nearby source. Stop and report if it grows by half.

## Acceptance

- Approval: without an approvalPurpose, approval-request, terminal receipts and external receipts on a child name the root owner, whether or not the child has its own owner. The child's owner is refused as approver on an owner step and in an external reply.
- Approval: on a child, a terminal approval without an approvalPurpose is accepted only from the root owner, and only if the role allows them. Anyone else who has the role gets approval.rejected before any prompt, and nothing is written. Roots behave as on main.
- Approval: show, next and prime name the root owner for such a terminal approval. If the role names somebody else, they offer the other channel. If the terminal is the only channel, they offer no command, and approval-request and the step are refused with a code.
- Approval: receipts saved under the child's own owner, or null, and receipts typed by somebody other than the root owner still pass check, and the item can go on. Any other owner that is not the root owner fails with history.approval_subject. No live command can save an old-style receipt. A decision for the old subject is refused with approval.rejected and writes nothing.
- Approval: requests, receipts and replay of transitions with an approvalPurpose do not change.
- Ownerless: show, next, prime, replace, import and steps on the root and its children do not crash. any, creator-pair, direct-person and the creator under creator-or-owner work, and check accepts the result. Everyone else gets states.actor.
- Ownerless: root-owner steps, effective-assignee steps without any assignee, and steps with approvals are refused with states.actor, before any prompt or provider call. prime, show, next and parent hints do not suggest them. Suggested commands contain no null.
- Ownerless: an unassigned item is not filtered out by person. Plain output says none. docs/workflow-reference.md and docs/commands.md describe the new behaviour of both tasks.
- Both: outputs change only as listed in Design#output. The tests in Design#verification pass. compare-replay shows zero differences against main. The default workflow's commands, permissions, agent JSON, digests and history do not change.
- Both: core names no default kind, step, status, purpose, reviewer or setting. Nothing from the lists in Design#limits is added. Overlap and size are checked against Design#overlap and Design#size before shipping.

## Open questions

None.

## Notes

Fixes both known limits of PR 21, from its reviews 6474017062 and 6479962154. The owner decided both open questions on item 634 on 2026-12-24. A root without an owner works for roles that need none, and other steps are refused. Only the root owner may type a terminal approval on a child without an approvalPurpose. Old receipts still replay and roots keep their behaviour.
