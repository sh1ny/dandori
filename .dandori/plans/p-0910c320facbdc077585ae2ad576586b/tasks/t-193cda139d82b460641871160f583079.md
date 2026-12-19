---
format: 1
id: "t-193cda139d82b460641871160f583079"
kind: "task"
status: "done"
summary: "Reject missing, duplicate, relative and workflow-supplied executable grants before launching. Describe required providers once in order, never unused ones."
parent: "s-bea2d8523201d9c5ae618067161914f3"
depends: ["t-4d46c6ad6be047637f618444f4226225"]
design: ["p-0910c320facbdc077585ae2ad576586b#plugins","p-0910c320facbdc077585ae2ad576586b#registry","p-0910c320facbdc077585ae2ad576586b#loading"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:07Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:35:06Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:36:17Z","reason":"Implemented explicit plugin grant validation, describe contract parsing, and unified CheckRegistry registration in lib/src/plugin_transport.dart wired into loadWorkflow; test/plugin_grants_test.dart passes (+15)."}
seal: {"metadata":"f52cfb6aa370e18c18a1efb233ad814096b2dc8dc0c1e3bd3ddf5e9e24d4a854","structure":"28dab3aff99e2290efc7bc9b58f6b8be7067409a5a9164ef4e88d705eaf67515","Work":"ebc98d12a1acd277c822960375c74badcb30195fba838dbfaf3429808a060533","Acceptance":"380294b20370af4b514814bd46331c1c8636d512abdfd323ce6f0b4d62f20b0d","Notes":"a10d7096c50b4acc62ed714e9f2061cf535470ffcac18ad37a4bff5686e36ce3"}
---
# Resolve explicit grants and register provider contracts

## Work

Advice 1.1: a path grant trusts whatever occupies that path on each run, including later checkout replacements. Warn on in-project grants. Advice 1.3: every selected-store command including list and check requires every declared grant; general help outside a store launches nothing.

## Acceptance

- Reject missing, duplicate, relative and workflow-supplied executable grants before launching. Describe required providers once in order, never unused ones.
- Qualify names and validate closed schemas, provider identity, parameters, phases and result permissions identically to core handlers. Check describes only.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.

## Notes

Astra owns the locked tests in `test/plugin_grants_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
