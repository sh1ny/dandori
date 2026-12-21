---
format: 2
id: "t-44254a4548ed1f5ef97b7902b8869b2c"
kind: "task"
status: "done"
summary: "Close the lazy first-create race"
parent: "s-598952bc9740a7442bac40a987d1432e"
depends: ["t-39313324cb34e671c3bd3fbecb326e50"]
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules","p-a4006ff9ce317028e70d65366aa7c545#stores"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:12:50Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:48:59Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:55:34Z","reason":"Added WritePreparableSnapshot.prepareForWrite() so lazy first-create acquires real exclusion and rejects any non-empty or invalid view before configuration verification and publication. CI run https://github.com/sh1ny/dandori/actions/runs/50627534885 passed on ubuntu-latest, windows-latest and macos-latest."}
complexity: "involved"
seal: {"metadata":"cb89200354c3386d99a4d9a39da3f0139128864754f80b9507ad7bb99cb7e1cc","structure":"cb3e209c7e8f02d4e700611500c99d532e19a7189d5bd5c15f7b68d069b5dba5","Triage":"865769a12cf0db4bfe34f25eae0417cd268dd8dbabbe29e368ab43da3d0fc20f","Design detail":"722db0871ac8269ad1b06d471ff4636f6e99e54cb02ebe6795094d4c89173d70","Work":"029d04d23e31bb412cdc3213e1185065af0df285227d1cdc3626b9ebd2cc0e4e","Acceptance":"1767bd62a1c658f35268df5889145e92b3e784077ef3f78aad794dae052df749","Notes":"149c5e1086dcd070bf15dd8f7b67d55a7d7c7cefedd3f6f09a73624136be270a"}
---
# Close the lazy first-create race

## Triage

components: yes | lib/src/store.dart:809 | The guard needs the actual locked view.
state: yes | lib/src/store.dart:809 | First publication initializes storage.
concurrency: yes | lib/src/store.dart:809 | Two initial creators can race.
boundary: yes | lib/src/store.dart:809 | Paths and lock handles are OS resources.
volume: no | lib/src/store.dart:809 | One empty view is compared.
harm: yes | lib/src/store.dart:809 | A stale view could publish invalid records.

## Design detail

context: p-a4006ff9ce317028e70d65366aa7c545#context
decisions: p-a4006ff9ce317028e70d65366aa7c545#decisions
interactions: p-a4006ff9ce317028e70d65366aa7c545#interactions
state: p-a4006ff9ce317028e70d65366aa7c545#state
limits: p-a4006ff9ce317028e70d65366aa7c545#limits
verification: p-a4006ff9ce317028e70d65366aa7c545#verification

## Work

Make the absent-store path acquire real exclusion and revalidate the empty view and configuration before publication. Retain Markdown path and stale-revision protections and keep rejected preflight and previews lazy.

## Acceptance

- A same-ID or different-ID winner survives with no late publication. The configuration reread occurs under actual exclusion. Reads and previews do not initialize the store.
- Keep LF and CRLF revision parity, late replacement refusal and lock release on error. Use isolated real Markdown directories and event-driven races.

## Notes

Baseline: test/guard_markdown_test.dart. Keep locked inputs unchanged.
