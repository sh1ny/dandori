---
format: 1
id: "e-bd79616a3986c95ee9715e24479f91d8"
kind: "epic"
status: "done"
summary: "Keep test locks with their workflow"
parent: "p-b231681eeca32feb60a5f7092b291df2"
depends: []
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#split","p-b231681eeca32feb60a5f7092b291df2#changes"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:18:13Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T03:00:49Z","reason":"Both stories are done: 'Bind lock settings and consumers by format' (s-59d31c8129db8301d7444070b1f85c41) and 'Run only bound graph checks and waiting priorities' (s-698181072017bef3c15071d999a91f0c). Replay of the final code c7dfd24 against main d797516 has no differences over 234 records and 1,123 prefixes, and CI run 51487161373 attempt 3 passed on Windows, macOS and Linux. The owner approved finishing on 2026-12-24 on item 635."}
seal: {"metadata":"3ccf3491a9b71edcf57c917937ed277e0f75589bdefc4096935cda0ede2c6f9b","structure":"e5a74df7b2999b9e2a73a06c2a497e1fe48919f7d5506bc06827b458a1bb41dc","Outcome":"f70b09e7bc0a5ac4a7ac64989b203fc6099fb97f2bdb7636c6d807659d11077b","Acceptance":"e229a03c628152b186395b6f74035837795e510542c4872b8900459b0a0e0517","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep test locks with their workflow

## Outcome

An unrelated workflow owns its own settings and checks. Reopening a default store still protects every locked file.

## Acceptance

- Bind format settings, pairings and readers first. Review and finish that story before the next code commit.
- Move graph validation and waiting priority together in the second story. Keep all existing default commands, history and proofs. No C or part III changes.

## Notes

None.
