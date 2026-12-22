---
format: 2
id: "t-6afb2baa072be09e47194bd3ba12d33e"
kind: "task"
status: "done"
summary: "Validate output slots before execution"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-18fdc814ed97385ef35772f008bfbba0"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:36Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:53Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:42:20Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T07:19:57Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T08:01:42Z","reason":"Commits 63ca556 and 2dd66f9: output slot and anchor validation complete, PR review clean, CI 51002283320 green on all three OSes."}
complexity: "involved"
seal: {"metadata":"a740783875d1de5cbe8d151ca7dc9688f6ec0ff3bbdbe98ee629f4c511b8eda9","structure":"ef1d1303b0258cc3b470c265a414aff00dcbb22db964f168913f7c79c26a8010","Triage":"3f2da9237e9d9f7c080946949a28157494b0757fa4a7664a1d0c507b6e73655f","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"260515cf0b7f0ecdf5a89025b16b1316d2ce04c3e94079ce61972ab5c051055f","Acceptance":"e822038f5f056f3170f0b9bd23a033ca155c2085431a5257b12b3aeb6629113e","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
- Allow pure hooks on checks, reads and the workflow. Declare targets and slots. Supply immutable target, binding, selected item or parent, current replay, chosen read or transition and computed guidance as applicable. A workflow prime rule needs no item.
- At load reserve every top-level core key per target, even absent optional keys and extensions itself. Permit custom top-level keys and extensions.<moduleId> children. Reject duplicate claims across all possible projections, even disjoint predicates. Identify both declarations and the conflicting path. Keep target namespaces independent.
- Use one producer per slot. Aggregate repeated inputs without another write. Reject undeclared or repeated writes, invalid JSON and exceptions with module and target diagnostics. Preserve the session fallback. Core chooses readiness, grouping, permissions and command before projection.
- Use one ordered plain and JSON interface. Reject unknown field anchors. Keep anchor position even when its value is absent. Break ties in registration order. Omit empty extension maps.

## Notes

None.
