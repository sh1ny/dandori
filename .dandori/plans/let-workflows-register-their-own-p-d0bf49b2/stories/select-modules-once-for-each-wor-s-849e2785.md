---
format: 3
id: "s-849e27852ef5ab24478c2f2c06f82a86"
kind: "story"
status: "open"
summary: "Select modules once for each workflow"
parent: "e-f6d0b9d8f6e0d905c55ffd43876d1a0f"
depends: []
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:08:56Z"}
seal: {"metadata":"62acb5425f5ba7d4474b4103be24efdd3e278c03c28d2c12e518cb299e99b368","structure":"a6ca74fdefbee6d3f810b04b23a8202a23bb9969f16439c4a01db0de31c72793","Scenario":"69a05727790078470646164b079b707f5c40bb4a9f447a99149df5135fd0f83b","Acceptance":"0d33475e691cd5d3969f85cc060919f4c3196a237ce587e4b6b9dc8d0c8d557c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Select modules once for each workflow

## Scenario

An embedding host needs two simultaneous workflows with different rule names and settings.

## Acceptance

- Explicit selection isolates both runners. The v1 host preserves omitted bindings and refuses untrusted or ambiguous configuration.
- Unknown and repeated IDs or an attempted selection patch fail before provider calls. An empty selection accepts only core names.
- The editorial desk setting survives a valid patch. Wrong types, extra keys, duplicate owners and missing references give located failures.
- Interleaved runners can reuse a name without leaking settings. A selected name cannot be shadowed. An unselected name can be reused.
- The same custom check works after copies and in graph replay. Setup rejects invalid local declarations without starting a provider.
- Changing selection or a patch while the prompt is open refuses publication and leaves the history unchanged.

## Notes

None.
