---
format: 2
id: "t-6afb2baa072be09e47194bd3ba12d33e"
kind: "task"
status: "open"
summary: "Validate output slots before execution"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:36Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:53Z","section":"Acceptance"}
complexity: "involved"
seal: {"metadata":"3af6e6d273a8520c2e701b5f7544c678923a8661f51451d782230a6b5ced4a68","structure":"ef1d1303b0258cc3b470c265a414aff00dcbb22db964f168913f7c79c26a8010","Triage":"3f2da9237e9d9f7c080946949a28157494b0757fa4a7664a1d0c507b6e73655f","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"260515cf0b7f0ecdf5a89025b16b1316d2ce04c3e94079ce61972ab5c051055f","Acceptance":"b3b2bdb102df260a24bd4d11f401dcf8edf620db3f5d425ab08054b1092d043a","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Validate output slots before execution

## Triage

components: yes | lib/src/discovery.dart:345 | Compile target-local top-level and namespaced claims, core reservations and stable insertion anchors. Isolate hook failures and reject late undeclared writes.
state: yes | lib/src/discovery.dart:345 | Reuse the selected graph without changing it.
concurrency: no | lib/src/discovery.dart:345 | Read one immutable view without starting another writer.
boundary: yes | lib/src/discovery.dart:345 | Collisions fail without live items. A failing hook produces no partial briefing and cannot overwrite a command or actor.
volume: no | lib/src/discovery.dart:345 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/discovery.dart:345 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Compile target-local top-level and namespaced claims, core reservations and stable insertion anchors. Isolate hook failures and reject late undeclared writes.

## Acceptance

- Collisions fail without live items. A failing hook produces no partial briefing and cannot overwrite a command or actor.
- ModuleDescription.target takes ModuleTarget, an enum limited to show, next, waiting and prime. Strings and misspelled targets are compile-time errors (item 607).

## Notes

None.
