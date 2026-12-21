---
format: 2
id: "t-b2cfb6618d8968b53b0ece4f41381030"
kind: "task"
status: "open"
summary: "Bind checks and reads per runner"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-4c32e7b7baba92e4c801873782a984a7"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:06Z"}
complexity: "involved"
seal: {"metadata":"9f93eaf5724706b4fd3d10f01a351d9d50379eb155a7300cca205404b80948d9","structure":"a5a45478fb263886890e2d91787ca610ead1d70ca19c902223590b161209adef","Triage":"5213f94a1dc0580ba50bc4fa4be1344b1e8b98af5cc018e5935e9d90c34c1458","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"927935ec2abc65d1b04c6d86afecf27afead0bba003ef4b4801484abca016c20","Acceptance":"9fd269498c88adcc31c659581c6e7b64bfcc9fb05f9d87acfcb6c5b50a0b3f7c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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

## Notes

None.
