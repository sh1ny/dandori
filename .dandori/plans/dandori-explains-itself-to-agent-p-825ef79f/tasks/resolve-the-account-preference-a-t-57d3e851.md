---
format: 2
id: "t-57d3e85102b45e40fbec44c4567a6960"
kind: "task"
status: "done"
summary: "Add native prime dispatch, rules, absent-store guidance and standalone person settings without changing write identity requirements."
parent: "s-2739e0a6e50955aa25245ee9fe737292"
depends: []
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:09:12Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:24:36Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:40:16Z","reason":"Implemented account person preference, reserved prime across compilation and setup, added host help, and verified CI green on run 50632138993 (04e6bb4)."}
complexity: "involved"
seal: {"metadata":"7ed2b81a2a4c467236ef3d20a8e55e653d8fb39599a6cd4ac6109039b17490e6","structure":"db8f8a923e15ae7b58a151cd5cc7d64559ea50820cb9c8988f880c7f3d9afe58","Triage":"1696d7a1976dc9f45d6a56b82039a7a588f6b67d907f2c77d20c2abd1c347020","Design detail":"b25d76a2f5bb284bfde5ec869ecd533f75c44ca9b86c8d7f34d6992bb3227c82","Work":"ab088cd6e56b47b708256940dcc592d0725cb3928ea1dae2f1e71887374a8091","Acceptance":"04b7653ada55bfd94e156b7a45b16b81bd5f96c40879c03f6caabbfda5db1ba7","Notes":"b505ea407f00dbaa5832fbc260f9747ef0faf817efe0434829ad7b78df14cd07"}
---
# Resolve the account preference and bootstrap prime

## Triage

components: yes | lib/src/cli.dart:78 | Host flags select a preference or read.
state: yes | lib/src/cli.dart:78 | Account file outlives sessions.
concurrency: yes | lib/src/cli.dart:78 | Atomic replacement protects readers.
boundary: yes | lib/src/cli.dart:78 | Config must never fall back to the project.
volume: no | lib/src/cli.dart:78 | One bounded preference.
harm: yes | lib/src/cli.dart:78 | A default must not imply consent.

## Design detail

context: Setup currently assumes a target.
decisions: Handle preference-only modes before project discovery.
interactions: Resolve explicit, saved or ask once in runCli; no injection on writes.
state: p-825ef79f119e8328158b71508eaf66a2#state
limits: One strict 4 KiB document, validated before replacement.
verification: Drive native processes with isolated config homes and project directories.

## Work

Implement standalone set, clear and preview, config diagnostics, identity validation and visible source. Route prime through normal root and workflow resolution including absent and empty stores. Reserve prime against all workflow commands including setup compilation. Document options in global and setup help. Supply stable rule IDs and restricted actions including imports and hidden owner transitions. Keep the host out of workflow policy.

## Acceptance

- Fresh reads leave no store, setting a preference works across roots and explicit override never persists.
- Reject malformed, oversized, linked or unsupported preferences without replacing them. Preview and clear are idempotent.
- Only prime reads the default. Missing identity, delegated owner writes and piped decisions remain refused.

## Notes

Baseline: test/prime_identity_test.dart. Follow the epic review and release gates.
