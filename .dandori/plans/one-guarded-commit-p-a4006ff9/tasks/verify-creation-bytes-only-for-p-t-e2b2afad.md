---
format: 2
id: "t-e2b2afada0dcd3c4604c4702cc9de344"
kind: "task"
status: "done"
summary: "Verify creation bytes only for pending roots"
parent: "s-1ea78aefa7b5ac86963fc90191975418"
depends: []
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules","p-a4006ff9ce317028e70d65366aa7c545#scope","p-a4006ff9ce317028e70d65366aa7c545#sources"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:13:30Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T12:59:02Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:51:02Z","reason":"Implemented release receipt indexing and pending-only creation digest verification in lib/src/release.dart. CI run https://github.com/sh1ny/dandori/actions/runs/50633249432 passed on windows-latest, ubuntu-latest and macos-latest."}
complexity: "complex"
seal: {"metadata":"9ed10306488018f2f93897410f344b2daaf394815c99b1e1166d624228e30510","structure":"72cfcdfa430054ea926c73f70b14d79a648203bc01cd6b86d94ec342fce0e9dc","Triage":"f0648062b83f6f1185e5fc9b9e33b12a86e2851cb098e83a291a9a4f02067659","Design detail":"722db0871ac8269ad1b06d471ff4636f6e99e54cb02ebe6795094d4c89173d70","Work":"9815faf60e6c99040204a3a3a95b417920e42db13f0668fffa251e28859ca8f7","Acceptance":"d7791dc760cff05b9419b57c75ce655fe1ba3330c4554e16243641cf5eb8fa2b","Notes":"7f8754b37df2abfd37f6d50cd9ca4df7e063194859d170464a6a3feecf803ad4"}
---
# Verify creation bytes only for pending roots

## Triage

components: yes | lib/src/release.dart:269 | Codec and history constrain derivation.
state: yes | lib/src/release.dart:269 | Creation bytes must match the receipt.
concurrency: no | lib/src/release.dart:269 | Pure projection uses one captured view.
boundary: yes | lib/src/release.dart:269 | Historical workflow identities can differ.
volume: yes | lib/src/release.dart:269 | Index ownership once per graph.
harm: yes | lib/src/release.dart:269 | A mistaken digest check can strand valid work.

## Design detail

context: p-a4006ff9ce317028e70d65366aa7c545#context
decisions: p-a4006ff9ce317028e70d65366aa7c545#decisions
interactions: p-a4006ff9ce317028e70d65366aa7c545#interactions
state: p-a4006ff9ce317028e70d65366aa7c545#state
limits: p-a4006ff9ce317028e70d65366aa7c545#limits
verification: p-a4006ff9ce317028e70d65366aa7c545#verification

## Work

Implement receipt inspection and reconstruction behind the guard, reusing existing release derivation without changing format. Handle invalid receipt data before unsafe casts. Use loaded inputs and treat submit pins as diagnostic hints only.

## Acceptance

- Check shape, ownership and unique IDs. Only pending roots pay for count and full ordered creation digest checks; never overwrite siblings or compare progressed bytes as initial ones.
- Changed, empty or absent pins allow publication and digest-identical repair. Mismatches write nothing for that root; distinguish count, digest and source drift, showing expected and actual inputs, release actor and timestamp and compatible restoration steps.
- Preserve legacy and complete records without migration. No new submit policy, receipt fields or workflow changes.

## Notes

Baseline: test/guard_digest_test.dart. Keep locked inputs unchanged.
