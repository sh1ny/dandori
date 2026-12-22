---
format: 2
id: "t-b2cfb6618d8968b53b0ece4f41381030"
kind: "task"
status: "done"
summary: "Bind checks and reads per runner"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-4c32e7b7baba92e4c801873782a984a7"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:06Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:27:42Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:30Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:04Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T00:47:44Z"}
  - {"action":"edit","to":"active","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:58:37Z","section":"Notes"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T01:18:03Z","reason":"CI run 50942013778 passed on ubuntu-latest, macos-latest, and windows-latest for d5f9024; seam_contract_test, seam_editorial_test, seam_registration_test, and seam_review_fixes_test pass."}
complexity: "involved"
seal: {"metadata":"a0c088d1271696b25e073b02c5e3a607d219a2033963964555b1e6fbc6f334ca","structure":"a5a45478fb263886890e2d91787ca610ead1d70ca19c902223590b161209adef","Triage":"5213f94a1dc0580ba50bc4fa4be1344b1e8b98af5cc018e5935e9d90c34c1458","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"927935ec2abc65d1b04c6d86afecf27afead0bba003ef4b4801484abca016c20","Acceptance":"bf0e9d2be5e8ac54bd782c2dfb8d729ebf614ba356d680388667147fdf564fa3","Notes":"210da6f19176c2939f77c3e625db4f9fafb701d7f0236f4e46d028589b38cbb8"}
---
# Bind checks and reads per runner

## Triage

components: yes | lib/src/checks.dart:306 | Expose the trusted registration types and read-only views through the public package. Bind checks and reads once, keeping selected names distinct from external handlers.
state: yes | lib/src/checks.dart:306 | Keep compiled bindings isolated across projects.
concurrency: yes | lib/src/checks.dart:306 | Interleaved callers must not share mutable configuration.
boundary: yes | lib/src/checks.dart:306 | Interleaved runners can reuse a name without leaking settings. A selected name cannot be shadowed. An unselected name can be reused.
volume: no | lib/src/checks.dart:306 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/checks.dart:306 | A wrong binding can run another workflow rule.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Expose the trusted registration types and read-only views through the public package. Bind checks and reads once, keeping selected names distinct from external handlers.

## Acceptance

- Interleaved runners can reuse a name without leaking settings. A selected name cannot be shadowed. An unselected name can be reused.
- Export narrow ModuleCheck and ModuleReadStep contracts, not RegisteredCheck or RegisteredReadStep. No exported registration type exposes cycle, review, reviewer or round fields. Move cycle requirements and reviewer options to module declarations. Do not expose requiresOptionalStructuredField on the check contract.
- The public graph view and nested item data reject mutation. It exposes neither codec nor registry, even through the runtime object. A check cannot change the snapshot seen by the next reader.
- All reachable public callback inputs are neutral: snapshot and replay checks, read steps, section validators, descriptions, rule predicates, graph views and rows, Item, workflow and transition views. No cycle, round, reviewer, review, pass, verdict, codec or registry members, including inherited properties and nested types. Project narrow views rather than exposing engine contexts. Preserve graph.byId[id].item.
- Checks return a Diagnostic (rule, location, field, reason, repair) on failure and null on success. ModuleReadStep has no acting role field. Bind the role from YAML readCommands.actorRole, validating it against declared roles at load (item 607).
- Core has no branch on module id. The default workflow's checks, read steps and shapes live in the shipped module and merge like any other module; no private default tables remain in core.
- At load, reject duplicate check names, read-step names and section shape IDs within their respective namespaces, including collisions with core and selected shipped registrations. Report modules.duplicate_owner and the conflicting name. Run test/seam_registration_test.dart.

## Notes

- A passing test runs one module check and one module read step through their adapters and verifies both results.
