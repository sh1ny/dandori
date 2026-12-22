---
format: 2
id: "t-ae6e49dcae72662ecd83656bf071756d"
kind: "task"
status: "done"
summary: "Project waiting guidance and read choices"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-6afb2baa072be09e47194bd3ba12d33e"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:42Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T08:33:54Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:03:17Z","reason":"Commits 43611f4 and 49743c8: waiting guidance and read choices moved to shipped registrations with regression tests, PR review clean, CI 51016193269 green on all three OSes."}
complexity: "complex"
seal: {"metadata":"2becead197db16c2c70ecfc98a6a9bb749640f4081ff331b1c03abed61518019","structure":"7e99b00bad950051b4f5329b419d0ffbf8314953d5eb5165b620bb001ee9527a","Triage":"75e9c2815da54cccd6d92e2450f7daa8e1900edac1bae083f90294a54d33a567","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"42433e1e12e38359d8e352c249123f8c1d1724de58d82cff079a0a2981f7694a","Acceptance":"e1d7aa73b837fc10adbacb0821cd0569e33f69eb9a39077a8d79c94c369f335c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Project waiting guidance and read choices

## Triage

components: yes | lib/src/discovery.dart:1217 | Register the existing parent and read projections with the same slot contract. Derive validated choices without giving hooks command construction.
state: yes | lib/src/discovery.dart:1217 | Reuse the selected graph without changing it.
concurrency: no | lib/src/discovery.dart:1217 | Read one immutable view without starting another writer.
boundary: yes | lib/src/discovery.dart:1217 | A waiting editorial parent has custom fields and no review hints. Default reviewer options, rounds, blockers and CI fields keep their positions and values.
volume: yes | lib/src/discovery.dart:1217 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/discovery.dart:1217 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Register the existing parent and read projections with the same slot contract. Derive validated choices without giving hooks command construction.

## Acceptance

- A waiting editorial parent has custom fields and no review hints. Default reviewer options, rounds, blockers and CI fields keep their positions and values.
- Project waiting rows in buildWaitingParentGuidanceDetails. Only shipped registrations supply review, reviewers, ci, openBlockers, round and roundLimit there and reviewers on prime read guidance. Preserve JSON types and omission conditions.
- Use the same declared read option metadata and choice projection in selectNextGuidanceChoice, _activeReadStepHint and prime. The workflow selects commands and allowed option names. Only core formats argv, placeholders and missing inputs. Do not parse hints into commands. Check editorial guidance has no review key.

## Notes

None.
