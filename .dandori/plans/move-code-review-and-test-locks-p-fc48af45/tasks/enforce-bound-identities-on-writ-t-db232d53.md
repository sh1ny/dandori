---
format: 2
id: "t-db232d5363a156fd0685002a10c04cb5"
kind: "task"
status: "done"
summary: "Use the bound identity on transitions, edits, imports and replay, including inherited context and the approval fence."
parent: "s-d71964872f140933aed29143750f4df3"
depends: ["t-52172b3d79077f6b0d52898d6d33d3a6"]
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#verification","p-fc48af457dd80ae8e80a065fa42f4231#recheck"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:28Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T02:53:46Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-23T02:53:59Z","reason":"test/seam_role_identity_test.dart passes 33 of 33 and seam_guard passes. The shared permission check from t-52172b3d already covers this task, so it has no code commit of its own. CI passed on all three systems at 032df06 (run 51226497943). 8cd1165 passed on Ubuntu and Windows (run 51229597267). GitHub had no macOS runner for that run."}
complexity: "complex"
seal: {"metadata":"45843cdf06f8820aaed6bdcd2391af1a533b0d4936ac626934bdcb011c7524d8","structure":"f55aa7e3848b5194ad692cf450d8bf72a442dd0ae5c275e0fc111bda42ab837a","Triage":"dd79a85785b0d4750c41e960e014ddd4d53762dfefc0ba39f3feafb2259c5bac","Design detail":"cb77edfa84d13bb2aec8b9bff86c8b0a0dc483258dffda9951c96225da51706c","Work":"ecb5055275119051ef7e0acdba07c8d81a4fcf876e7872a28393b031f49db988","Acceptance":"05e959d1f146af76f4ef402d3cbad0b93be27765c7317549eae4148b19ac62d9","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Enforce bound identities on writes and replay

## Triage

components: yes | lib/src/integrity.dart:1109 | Keep person and agent validation separate from reviewer independence. Recheck configuration, revision and actor under lock after confirmation.
state: yes | lib/src/integrity.dart:1109 | Keep history, locks, digests and seals unchanged. No migration.
concurrency: yes | lib/src/integrity.dart:1109 | An approval can outlive the configuration it was made under.
boundary: yes | lib/src/integrity.dart:1109 | A display label cannot establish permission.
volume: yes | lib/src/integrity.dart:1109 | Do not add graph walks or provider calls per event.
harm: yes | lib/src/integrity.dart:1109 | Reject unauthorized writes without changing store bytes. Replay rejects the same wrong pairs. Any accepts all valid actors, not malformed identities.

## Design detail

context: A display label cannot establish permission.
decisions: Use one permission decision and retain deferred checks when actor context is missing.
interactions: Keep person and agent validation separate from reviewer independence. Recheck configuration, revision and actor under lock after confirmation.
state: Keep history, locks, digests and seals unchanged. No migration.
limits: Do not add graph walks or provider calls per event.
verification: Run test/seam_role_identity_test.dart and the relevant existing seam suites.

## Work

Use the bound identity on transitions, edits, imports and replay, including inherited context and the approval fence.

## Acceptance

- Reject unauthorized writes without changing store bytes. Replay rejects the same wrong pairs. Any accepts all valid actors, not malformed identities.
- Exercise creator-pair with and without agent, creator-or-owner through both alternatives, direct-person, inherited root-owner and effective-assignee on live and historical records.
- Check edits, imported records and approval source drift with an event barrier. Keep stale or malformed evidence refusals and seam_guard intact.

## Notes

None.
