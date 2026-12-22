---
format: 2
id: "t-f04138276edd84940bd4738e3a626911"
kind: "task"
status: "done"
summary: "Describe a selected item and its next action"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-6afb2baa072be09e47194bd3ba12d33e"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:39Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:42:24Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T08:01:49Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T08:50:22Z","reason":"Commits d400dfc, 3f5b02c and d0b9f02: show/next/prime item descriptions and plain rendering complete, PR review clean, CI 51012343895 green on all three OSes."}
complexity: "involved"
seal: {"metadata":"f33f051017bef83d69d30467100114ad7ab86a3faa28ddbf90152da77f0e2567","structure":"bdc968cb8e56a81695c6d82c4c4b83f939dffbb0952dab4bfd9395ba851f4b84","Triage":"44ab34b610588733f99ba5ff8503411694f970a555b1cbe87afaa49e7b8508af","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"5c2c3ae96d5a92f070d934bcf9e949ccc80311e26912b21a4458e7f61e2c4c7e","Acceptance":"0faad797aadc7638e916dd4d144680828729b529ad0e4fb21af4f055ff7c2020","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Describe a selected item and its next action

## Triage

components: yes | lib/src/discovery.dart:408 | Invoke pure descriptions on show and next using the existing graph. Register default risk projections at their original positions and escape plain values.
state: yes | lib/src/discovery.dart:408 | Reuse the selected graph without changing it.
concurrency: no | lib/src/discovery.dart:408 | Read one immutable view without starting another writer.
boundary: yes | lib/src/discovery.dart:408 | A ready editorial child shows the desk on both reads without risk data. Default field order and omission match the integrated baseline.
volume: yes | lib/src/discovery.dart:408 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/discovery.dart:408 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Invoke pure descriptions on show and next using the existing graph. Register default risk projections at their original positions and escape plain values.

## Acceptance

- A ready editorial child shows the desk on both reads without risk data. Default field order and omission match the integrated baseline.
- Apply every bound description once per target and item in declaration order. Reuse graph replay. No transition preparation, provider calls, extra store scans, Git commands, per-record workflow copies or replay to describe an item.
- Use buildItemPayload for show and selected next, and _projectLiveItem for prime next. Shipped describe registrations alone own tier, risk and triage with original JSON types and omission. Wrap existing policy readers without a separate compatibility callback.
- Demonstrate both a top-level desk field and a namespaced field with the public editorial module. Check labeled, escaped plain values and preserve existing default formatting.

## Notes

None.
