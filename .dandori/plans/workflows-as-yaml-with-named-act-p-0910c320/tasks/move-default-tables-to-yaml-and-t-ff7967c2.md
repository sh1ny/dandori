---
format: 1
id: "t-ff7967c248a1707d020314e9efe416fa"
kind: "task"
status: "done"
summary: "Replace the Dart table with a cached final loaded from shipped lib/workflows/default.yaml; migrate const callers. Default and explicit YAML agree on mixed formats, history, seals, advice and typed acceptance."
parent: "s-6e76383331b1d89d43e635bf9e4ad955"
depends: ["t-c8f95ff4d48b38a392049dd4151f995d"]
design: ["p-0910c320facbdc077585ae2ad576586b#loading","p-0910c320facbdc077585ae2ad576586b#registry","p-0910c320facbdc077585ae2ad576586b#schema","p-0910c320facbdc077585ae2ad576586b#graph"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:56Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:24Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:42:23Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:46:00Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:16:06Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:20:39Z","reason":"Shipped default workflow as lib/workflows/default.yaml with reproducible bundle generator and CI byte-equality check, replaced Dart defaultWorkflow table with cached YAML-compiled final, and migrated const callers; default_yaml_test.dart (all 8 Task 7 cases; 6 patch-dependent cases scoped to t-912f793b/t-4d46c6ad), workflow_test.dart (+1), review_test.dart (+14), execution_test.dart (+13), and real store check all pass."}
seal: {"metadata":"d1d92019c5b8209f7fb69811dc6b72826fb77670178ca1956fbbc693923a5cbe","structure":"1678d633a95c521ec15aa50626b0fdfe949b1f5d157f508e10b5e5b03c76cf38","Work":"24b5d74c6ba1ec3a6f1ebd320977ff3ce130c9786406f6674bec95a090274776","Acceptance":"0df4f42c51be1804947f192e3d8ea6bfb174e8d12ebea1fbcc42026db22ca753","Notes":"e1dc4b816df06a48af33a63a56ab8b301158818e9889bbf07022ccdb45268bb3"}
---
# Move default tables to YAML and protect safety checks

## Work

Advice 1.6 mapping: structuralValid is mandatory candidate validation; distinctReviewer is reviewer authorization; locksMatchLatestPass and immediatelyAfterPass are pass-bound lock invariants; terminalConfirm is a direct interactive host guard. Bind noBlockingQuestions to pass eligibility, reviewVerdict to structured preparation plus replay, reviewAdvice to prompt augmentation and reviewPacket to a read handler. Keep noBlockedAncestor, allDependenciesDone, parentChildrenComplete, noLiveChildren and noLiveDependants as snapshot checks with their existing state invariants. Do not expose protected guards as negatable predicates or removable bypasses.

## Acceptance

- Replace the Dart table with a cached final loaded from shipped lib/workflows/default.yaml; migrate const callers. Default and explicit YAML agree on mixed formats, history, seals, advice and typed acceptance.
- Removing or negating a safety guard cannot forge a pass or acceptance. Replay rejects tampered evidence. Run existing review, custom-workflow and execution contracts as regression coverage.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.
- For the format 2 acceptance transition declare an ID-addressable guards list including terminalConfirm. Reject removal of this required binding at load time; enforce it outside predicates. An action cannot supply the destination, pass position, assurance, person or agent even with matching evidence declarations on the binding and handler. Reject at load with workflow.protected_output and the key, or refuse the action with that rule and field before writing or prompting. An unrelated undeclared-output error is insufficient.
- Scope this migration to the shipped data, guard bindings, const callers and existing review path. The downstream patch and action tasks own their integration cases in this file: t-912f793b proves patch removal fails and t-4d46c6ad proves forged custom outputs fail. Do not implement their dispatchers during migration.

## Notes

Astra owns the locked tests in `test/default_yaml_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
