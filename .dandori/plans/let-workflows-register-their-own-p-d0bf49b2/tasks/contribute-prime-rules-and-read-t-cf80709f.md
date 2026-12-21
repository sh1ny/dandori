---
format: 2
id: "t-cf80709fdabfeadf014debda9c5dae62"
kind: "task"
status: "open"
summary: "Contribute prime rules and read labels"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-6afb2baa072be09e47194bd3ba12d33e"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:45Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:54:01Z","section":"Acceptance"}
complexity: "involved"
seal: {"metadata":"c80c20654272ae43749e55df018522adf19bd48389f519889bfe8477a245b5ae","structure":"86072b16813989a7eeffe35f3b041413596f501eff20c36da2d787b307f67de3","Triage":"3ffc9d189819023b9cafdf9a36f1964d7aa826faf64c7866df9a69b3f97fee59","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"b5068955dfac054589c685d4ccc24ee0da6369d93d4307e0baf9609ee6174a50","Acceptance":"de24c11492e9ad8ce75da72badba9f5ac303a6edcef7fc34cb203bc39a60d082","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Contribute prime rules and read labels

## Triage

components: yes | lib/src/prime.dart:233 | Project registered actor labels and anchored workflow-wide rules from the actual bindings. Keep the absent store, empty store and compact session paths consistent.
state: yes | lib/src/prime.dart:233 | Reuse the selected graph without changing it.
concurrency: no | lib/src/prime.dart:233 | Read one immutable view without starting another writer.
boundary: yes | lib/src/prime.dart:233 | Independent review occurs once only when required. An editor gets the registered label. Session output excludes arbitrary descriptions and respects the byte cap.
volume: yes | lib/src/prime.dart:233 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/prime.dart:233 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Project registered actor labels and anchored workflow-wide rules from the actual bindings. Keep the absent store, empty store and compact session paths consistent.

## Acceptance

- Independent review occurs once only when required. An editor gets the registered label. Session output excludes arbitrary descriptions and respects the byte cap.
- For a module read, project the role from the selected YAML readCommands binding, not from module code. Reject undeclared roles before execution. Preserve legacy workflow defaults (item 607).

## Notes

None.
