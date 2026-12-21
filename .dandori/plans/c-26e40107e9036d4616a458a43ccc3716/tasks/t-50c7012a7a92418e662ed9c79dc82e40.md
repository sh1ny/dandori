---
format: 3
id: "t-50c7012a7a92418e662ed9c79dc82e40"
kind: "task"
status: "dropped"
summary: "Pin the plan limit at first submission. Count completed verdicts, refuse excess rounds and preserve old histories across reloads for plans and quick changes."
assignee: "sh1ny"
parent: "c-26e40107e9036d4616a458a43ccc3716"
depends: []
design: ["c-26e40107e9036d4616a458a43ccc3716#context","c-26e40107e9036d4616a458a43ccc3716#decisions","c-26e40107e9036d4616a458a43ccc3716#interactions","c-26e40107e9036d4616a458a43ccc3716#state","c-26e40107e9036d4616a458a43ccc3716#limits","c-26e40107e9036d4616a458a43ccc3716#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-21T12:51:56Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-21T14:04:39Z","reason":"PR 16 golden-rule reviews 6440769542 and 6440838034 require a successor with workflow-defined cycles."}
complexity: "complex"
seal: {"metadata":"fc00297a4b2f9fbe196b34591ef500c1e1bd81b4f068f2ae7a1a26c6b290cf1e","structure":"82e8bb03ea12f7b624c782df16a330f2aeb0ffbfbbcaa48f2c3d3dc3aa147a69","Triage":"787cb907fc6a0155a8fc9228ef9ebec53521a732692155e8a2ccf8fe1afdd9dd","Design detail":"7b22d5afb4b11613fb54f4597537f597284c54b3963c66f7ac92807c4bce67dd","Work":"a724f3ac4f597eabf34fe458a293087620e32e6e215d1d5eb9d2aba22ec12cd9","Acceptance":"1ffbbba5990aa53e11d19eeb5d323927c1025e0c81526f43f9cce57ba5661e89","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Pin the plan limit at first submission. Count completed verdicts, refuse excess rounds and preserve old histories across reloads for plans and quick changes.

## Triage

components: yes | lib/src/workflow_loader.dart:2487 | Workflow compilation, live routing and history replay must agree on both cycles.
state: yes | lib/src/integrity.dart:529 | Plan submission gains sealed evidence. Existing submissions lack it.
concurrency: no | lib/src/engine.dart:3621 | Keep the same guarded write and configuration freshness checks.
boundary: yes | lib/src/workflow_loader.dart:2323 | Workflow authors can set new YAML fields that control owner intervention.
volume: no | lib/src/review.dart:1507 | Count once per verdict in the existing fold. No extra scans or external calls.
harm: yes | lib/src/code_review.dart:2473 | A wrong limit lets the same implementer continue after mandatory handoff.

## Design detail

context: c-26e40107e9036d4616a458a43ccc3716#context
decisions: c-26e40107e9036d4616a458a43ccc3716#decisions
interactions: c-26e40107e9036d4616a458a43ccc3716#interactions
state: c-26e40107e9036d4616a458a43ccc3716#state
limits: c-26e40107e9036d4616a458a43ccc3716#limits
verification: c-26e40107e9036d4616a458a43ccc3716#verification

## Work

Pin the plan limit at first submission. Count completed verdicts, refuse excess rounds and preserve old histories across reloads for plans and quick changes.

## Acceptance

- Without overrides both cycles allow three verdicts. Changing one cycle leaves the other alone. A step override wins in either direction. Bad values fail compilation. Existing code step patches still work.
- For a two-round plan, withdrawal and invalid reports do not consume a round. A request followed by a pass can be accepted. A second request or revision after the second pass cannot start round three. Refusal leaves history unchanged.
- A settings change before the first verdict or between verdicts does not change an existing cycle. A new cycle uses the new value. Old records without a pin replay as three, including under a different default. Invalid stored limits fail replay.
- With one code round, a request or revision after pass requires owner handoff. The same implementer cannot continue. A replacement starts batch one at global round two with open blockers intact. A pass at the limit still permits finish.

## Notes

None.
