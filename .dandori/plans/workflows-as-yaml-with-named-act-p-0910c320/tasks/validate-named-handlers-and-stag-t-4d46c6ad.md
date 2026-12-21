---
format: 1
id: "t-4d46c6ad6be047637f618444f4226225"
kind: "task"
status: "done"
summary: "Unknown and duplicate names, bad phases, undeclared targets and wrong parameter types fail before execution."
parent: "s-8b42685f623e112f6d5104283b87b266"
depends: ["t-c54e96ab9f73808d27553dc4b6080c88"]
design: ["p-0910c320facbdc077585ae2ad576586b#registry","p-0910c320facbdc077585ae2ad576586b#graph"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:04Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:22Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:42:01Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:45:58Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:28:18Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:30:11Z","reason":"Implemented ordered trigger action dispatch (create enter; transition leave, transition, enter), staged output chaining, conflict/lock/shape/evidence/protected-output validation, and atomic commit; test/workflow_actions_test.dart (+20) and test/default_yaml_test.dart (+14) pass."}
seal: {"metadata":"16247377a35848958fb5da72b911fbbf2da7229472ceef244374b0f5369aa1bf","structure":"57b26eb184a3cbfd9186a678183f0610c735c83d931a25097fb4105cdd51cf0f","Work":"07c7ef05b9b31e483ecbd0c0775861c8ec888067b968d18740646c5a8a3fce78","Acceptance":"ce9fa3c1824215c477a9174974152d975d7da8b98f4cce94fb4ee09e0beb10a0","Notes":"7b0555aca3e4f4fd3ec510ec800140b4ecb7ff07219c90845ab6509944e64a91"}
---
# Validate named handlers and stage trigger effects atomically

## Work

Extend the existing registry and expose public bindings for in-process checks and actions. Validate phase, parameter and output contracts before dispatch.

## Acceptance

- Unknown and duplicate names, bad phases, undeclared targets and wrong parameter types fail before execution.
- Creation enters once. Leave, transition and enter actions see earlier outputs in order. Denial runs none. Conflicts, protected fields, invalid sections, action errors, dry runs and storage failures cannot partially commit.
- Replay and reads never rerun actions. One successful transition makes one conditional write.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.
- Permit an authorized action to edit a lockable section before locks exist. Once a lock covers that section, reject action edits even with writesSections and matching binding and handler permissions. Validate produced evidence against the declared type before committing any output.
- Complete the custom action forgery cases in test/default_yaml_test.dart using the generic action output validator. The default table migration supplies the guards, not a second implementation of trigger dispatch.

## Notes

Astra owns the locked tests in `test/workflow_actions_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
