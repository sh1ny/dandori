---
format: 3
id: "t-f7b5878b4ad7c27769bd035baf2f6231"
kind: "task"
status: "dropped"
summary: "Resolve positive plan and code rounds in the workflow loader. Keep step overrides and existing patches working. Update the shipped workflow, bundle and configuration guidance."
assignee: "sh1ny"
parent: "c-26e40107e9036d4616a458a43ccc3716"
depends: []
design: ["c-26e40107e9036d4616a458a43ccc3716#context","c-26e40107e9036d4616a458a43ccc3716#decisions","c-26e40107e9036d4616a458a43ccc3716#interactions","c-26e40107e9036d4616a458a43ccc3716#state","c-26e40107e9036d4616a458a43ccc3716#limits","c-26e40107e9036d4616a458a43ccc3716#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-21T12:51:56Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T12:57:15Z"}
  - {"action":"drop","to":"dropped","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-21T14:04:55Z","reason":"PR 16 golden-rule reviews 6440769542 and 6440838034 require a successor with workflow-defined cycles."}
complexity: "involved"
seal: {"metadata":"f88f31d0c09abebfbc88c1addaccc64ca4e5cfb97b864802815c58747d648c2f","structure":"ff62b43b71d70d0bfc2f58fab9bc268e085b7c100faa3c33e47cce7c341a915e","Triage":"787cb907fc6a0155a8fc9228ef9ebec53521a732692155e8a2ccf8fe1afdd9dd","Design detail":"7b22d5afb4b11613fb54f4597537f597284c54b3963c66f7ac92807c4bce67dd","Work":"d5b0fca20c655c6ba9ecfb0041979c127dfe808c7cf353bc6b81ffc813d3fc18","Acceptance":"1ffbbba5990aa53e11d19eeb5d323927c1025e0c81526f43f9cce57ba5661e89","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Resolve positive plan and code rounds in the workflow loader. Keep step overrides and existing patches working. Update the shipped workflow, bundle and configuration guidance.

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

Resolve positive plan and code rounds in the workflow loader. Keep step overrides and existing patches working. Update the shipped workflow, bundle and configuration guidance.

## Acceptance

- Without overrides both cycles allow three verdicts. Changing one cycle leaves the other alone. A step override wins in either direction. Bad values fail compilation. Existing code step patches still work.
- For a two-round plan, withdrawal and invalid reports do not consume a round. A request followed by a pass can be accepted. A second request or revision after the second pass cannot start round three. Refusal leaves history unchanged.
- A settings change before the first verdict or between verdicts does not change an existing cycle. A new cycle uses the new value. Old records without a pin replay as three, including under a different default. Invalid stored limits fail replay.
- With one code round, a request or revision after pass requires owner handoff. The same implementer cannot continue. A replacement starts batch one at global round two with open blockers intact. A pass at the limit still permits finish.

## Notes

None.
