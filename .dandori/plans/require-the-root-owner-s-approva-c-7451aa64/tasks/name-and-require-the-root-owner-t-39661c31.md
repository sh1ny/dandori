---
format: 3
id: "t-39661c31f11cd42e704b4c408daf49d6"
kind: "task"
status: "done"
summary: "Name and require the root owner in approvals without a purpose, also at a terminal on a child. Keep old receipts valid. Meet the Acceptance bullets marked Approval, plus Both."
assignee: "sh1ny"
parent: "c-7451aa64ad439e4b6d79d982ce531ee5"
depends: []
design: ["c-7451aa64ad439e4b6d79d982ce531ee5#context","c-7451aa64ad439e4b6d79d982ce531ee5#decisions","c-7451aa64ad439e4b6d79d982ce531ee5#interactions","c-7451aa64ad439e4b6d79d982ce531ee5#state","c-7451aa64ad439e4b6d79d982ce531ee5#limits","c-7451aa64ad439e4b6d79d982ce531ee5#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-24T00:45:56Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T01:03:55Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T01:20:28Z","reason":"Built in 86c248d with review fixes in 669dbc0. approval_owner_test 30/30 and seam_role_owner_test 66/66 pass locally. CI on 669dbc0 is green on Ubuntu and Windows, macOS waits for a runner: https://github.com/sh1ny/dandori/actions/runs/51480722907. That run skips the locked suite because this task was still open."}
complexity: "involved"
seal: {"metadata":"c5783103d0b157fcd111486b13fdc67f37d807f340f9ce8b59ac8de6cc7792b2","structure":"deab312f6cc76e4366cd84088d568a3465069bcc773f31a50a99ba61d0bd9873","Triage":"be1fd3f57f47fd8e1c9c4137e6a06f27862836526ff6b044e8b4d3da71998421","Design detail":"2525647598b7bf6b856082a13e7db185020212c94038697dadaeda427281f0f7","Work":"edfb74292e71fe5d52a530fb89cee56c3bcc7da193389daff79faf0d80d0c1d0","Acceptance":"de9658d9a8bb7421e28bb6d0e44aedaa297204e9c8af18e230e8ff301afe077d","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Name and require the root owner in approvals without a purpose, also at a terminal on a child. Keep old receipts valid. Meet the Acceptance bullets marked Approval, plus Both.

## Triage

components: yes | lib/src/approval.dart:54 | Requests, live approvals, replay and guidance must agree on one owner.
state: no | lib/src/approval.dart:333 | Same receipt fields. Replay accepts one more owner value and still accepts the old one.
concurrency: no | lib/src/engine.dart:3015 | Same snapshot, lock and commit path.
boundary: yes | lib/src/engine.dart:1101 | An external approval provider receives the root owner instead of the child's owner.
volume: no | lib/src/graph.dart:48 | A few map lookups per decision.
harm: yes | lib/src/approval.dart:54 | On main the child's owner can approve a step alone at a terminal.

## Design detail

context: c-7451aa64ad439e4b6d79d982ce531ee5#context
decisions: c-7451aa64ad439e4b6d79d982ce531ee5#decisions
interactions: c-7451aa64ad439e4b6d79d982ce531ee5#interactions
state: c-7451aa64ad439e4b6d79d982ce531ee5#state
limits: c-7451aa64ad439e4b6d79d982ce531ee5#limits
verification: c-7451aa64ad439e4b6d79d982ce531ee5#verification

## Work

Name and require the root owner in approvals without a purpose, also at a terminal on a child. Keep old receipts valid. Meet the Acceptance bullets marked Approval, plus Both.

## Acceptance

- Approval: without an approvalPurpose, approval-request, terminal receipts and external receipts on a child name the root owner, whether or not the child has its own owner. The child's owner is refused as approver on an owner step and in an external reply.
- Approval: on a child, a terminal approval without an approvalPurpose is accepted only from the root owner, and only if the role allows them. Anyone else who has the role gets approval.rejected before any prompt, and nothing is written. Roots behave as on main.
- Approval: show, next and prime name the root owner for such a terminal approval. If the role names somebody else, they and parent hints offer the first external channel with its reference argument, prime inspects that channel, and the command runs as printed once the reference is filled in. If the terminal is the only channel, they offer no command, and approval-request and the step are refused with a code.
- Approval: when only the exact creator may run a step with such an approval, at a terminal or on an external channel, show, next, prime and parent hints keep both their person and their agent, or say that an agent is forbidden. Other creator hints keep their text.
- Approval: receipts saved under the child's own owner, or null, and receipts typed by somebody other than the root owner still pass check, and the item can go on. Any other owner that is not the root owner fails with history.approval_subject. No live command can save an old-style receipt. A decision for a subject whose owner changed is refused with approval.rejected and writes nothing. It stays valid when both owners are the same person.
- Approval: requests, receipts and replay of transitions with an approvalPurpose do not change, except under an ownerless root. lockDigest does not change.
- Ownerless: show, next, prime, replace, import and steps on the root and its children do not crash. any, creator-pair, direct-person and the creator under creator-or-owner work, and check accepts the result. Everyone else gets states.actor. For both creator roles, hints name the exact creator with their agent and never offer the direct owner route.
- Ownerless: root-owner steps, effective-assignee steps without any assignee, and steps with approvals are refused with states.actor, before any prompt or provider call. approval-request is refused too, with or without an approvalPurpose. prime, show, next and parent hints do not suggest them, also in the result of closing the last child. Suggested commands contain no null.
- Ownerless: an unassigned item is not filtered out by person. Plain output says none. docs/workflow-reference.md and docs/commands.md describe the new behaviour of both tasks.
- Both: outputs change only as listed in Design#output. The tests in Design#verification pass. compare-replay shows zero differences against main. The default workflow's commands, permissions, agent JSON, digests and history do not change.
- Both: core names no default kind, step, status, purpose, reviewer or setting. Nothing from the lists in Design#limits is added. Overlap and size are checked against Design#overlap and Design#size before shipping.

## Notes

None.
