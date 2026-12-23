---
format: 1
id: "e-bd79616a3986c95ee9715e24479f91d8"
kind: "epic"
status: "open"
summary: "Keep test locks with their workflow"
parent: "p-b231681eeca32feb60a5f7092b291df2"
depends: []
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#split","p-b231681eeca32feb60a5f7092b291df2#changes"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:18:13Z"}
seal: {"metadata":"30694d4a9dd4877b94a40d8b23271a9d54ccf2ef2d72955e67cf8c98881d2857","structure":"e5a74df7b2999b9e2a73a06c2a497e1fe48919f7d5506bc06827b458a1bb41dc","Outcome":"f70b09e7bc0a5ac4a7ac64989b203fc6099fb97f2bdb7636c6d807659d11077b","Acceptance":"e229a03c628152b186395b6f74035837795e510542c4872b8900459b0a0e0517","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep test locks with their workflow

## Outcome

An unrelated workflow owns its own settings and checks. Reopening a default store still protects every locked file.

## Acceptance

- Bind format settings, pairings and readers first. Review and finish that story before the next code commit.
- Move graph validation and waiting priority together in the second story. Keep all existing default commands, history and proofs. No C or part III changes.

## Notes

None.
