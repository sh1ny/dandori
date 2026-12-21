---
format: 2
id: "t-990d2dbed89c4c89635f2038cd38029f"
kind: "task"
status: "open"
summary: "Keep core independent of host defaults"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-6af0ba7248ced416ecc1538a3aa16de8","t-22f61cdbda41c16de0ace2e7db65ece8","t-f04138276edd84940bd4738e3a626911","t-ae6e49dcae72662ecd83656bf071756d","t-cf80709fdabfeadf014debda9c5dae62"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:48Z"}
complexity: "complex"
seal: {"metadata":"807a7be8adcb6e9fff6baa1925b690704fa7b09a42b239973a49d8f25e06ee34","structure":"b3ff799f730aa9395d8914f08578d34c75b7dbc1a914d0548ad67ec70f7cf593","Triage":"7d148b29393dbd1a272a5bb03fc9d9a1d8118a9ad8ac6429818ac32e3e11e670","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"b45757aa597751cefe75ccb16499521e5038d5a7787e439554697276e9e726a2","Acceptance":"c9d6b25f742abd5d6baf94515131e5ba0a9c9a4f1e220f48567ffdbaef142645","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep core independent of host defaults

## Triage

components: yes | lib/src/engine.dart:322 | Finish host binding and remove registry fallbacks. Separate generic execution libraries from legacy entry points. Resolve imports, exports, parts and conditional paths in the shipped library guard.
state: yes | lib/src/engine.dart:322 | Reuse the selected graph without changing it.
concurrency: no | lib/src/engine.dart:322 | Read one immutable view without starting another writer.
boundary: yes | lib/src/engine.dart:322 | Every execution root resolves and none can reach host or shipped module code, including indirectly. Compatibility callers still load their v1 workflows.
volume: yes | lib/src/engine.dart:322 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/engine.dart:322 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Finish host binding and remove registry fallbacks. Separate generic execution libraries from legacy entry points. Resolve imports, exports, parts and conditional paths in the shipped library guard.

## Acceptance

- Every execution root resolves and none can reach host or shipped module code, including indirectly. Compatibility callers still load their v1 workflows.

## Notes

None.
