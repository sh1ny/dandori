---
format: 2
id: "t-ae6e49dcae72662ecd83656bf071756d"
kind: "task"
status: "open"
summary: "Project waiting guidance and read choices"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-6afb2baa072be09e47194bd3ba12d33e"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:42Z"}
complexity: "complex"
seal: {"metadata":"fab7981e1a8c9ab0a705b5b1daf0f488c614ac7fa9b297d1b106436798c01a1a","structure":"7e99b00bad950051b4f5329b419d0ffbf8314953d5eb5165b620bb001ee9527a","Triage":"75e9c2815da54cccd6d92e2450f7daa8e1900edac1bae083f90294a54d33a567","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"42433e1e12e38359d8e352c249123f8c1d1724de58d82cff079a0a2981f7694a","Acceptance":"559d898fd6fb7819a8c03d29ed75db697fbbbf16d280c8e859bb6a0f6727ccb2","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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

## Notes

None.
