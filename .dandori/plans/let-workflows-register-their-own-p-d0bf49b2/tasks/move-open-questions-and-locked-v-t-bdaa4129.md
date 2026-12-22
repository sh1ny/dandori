---
format: 2
id: "t-bdaa41290960eda507f932bf3bc12993"
kind: "task"
status: "done"
summary: "Move open questions and locked validation"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-1bc3506a89e1d92a4a5049127d9e8286"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:41:12Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T04:06:32Z"}
  - {"action":"edit","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T04:21:52Z","section":"Notes"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T04:27:47Z","reason":"Moved openQuestions grammar, first-match lookup, and digests.blocking_questions locked check to lib/src/modules/default/open_questions.dart, removed KindSpec.openQuestionsSection, and completed PR review 6452970684 fixes in 10359f3. CI green on macOS, Windows, and Ubuntu at dd211c9: https://github.com/sh1ny/dandori/actions/runs/50971363010"}
complexity: "involved"
seal: {"metadata":"866293caf832a74bc82040d16a029a5b329e96f132b15f95e0e149fea6941027","structure":"3fc868e7a6a3e130e906b4c7f8a257fbe13d0020259d46e581e52dbe5e5b6af8","Triage":"b7b0a96ea0dc7ce9266f717f697376bcdefd4fd77d69145415911e6c49be0b8c","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"5ed852827596f5ec589cde8d3c56d269e76d09d44d288db66c55f90c6a259608","Acceptance":"47604f595731663684a07652518fc7772172943572a8cdf3f8d8e6cf6fa877aa","Notes":"b7adad8a684e1dfa2da8447d0ddf4c065836420714b013ee0a7e2d84eb68eff0"}
---
# Move open questions and locked validation

## Triage

components: yes | lib/src/integrity.dart:832 | Give the shipped module the questions grammar, section lookup and locked-phase validation. Retain the pass gate and legacy input spellings.
state: yes | lib/src/integrity.dart:832 | Preserve event positions and resulting locks.
concurrency: no | lib/src/integrity.dart:832 | Read one immutable view without starting another writer.
boundary: yes | lib/src/integrity.dart:832 | Blocking questions prevent a pass and invalidate locked history under their distinct rules. Nonblocking rows and None. still work.
volume: no | lib/src/integrity.dart:832 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/integrity.dart:832 | Inconsistent replay could authorize an invalid pass.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Give the shipped module the questions grammar, section lookup and locked-phase validation. Retain the pass gate and legacy input spellings.

## Acceptance

- Blocking questions prevent a pass and invalidate locked history under their distinct rules. Nonblocking rows and None. still work.
- Register openQuestions in the shipped module. Remove its codec switch, locked rule in generic replay and KindSpec.openQuestionsSection. Use a private first-match lookup in section order for both packet and check. Other reviewers need not use questions.
- Run locked validation after replay only at the old final-state check. Preserve states.blocking_questions at the pass gate and digests.blocking_questions on locked history, including failure order and location.

## Notes

The t-1bc3506a acceptance line requiring a malformed section to fail on import and decode with a located diagnostic (PR review 6452970684) is completed by commit 10359f38e12a8bd9ea792804d502f6524b59c176, which also rejects async Future-returning section validators and adds the on-disk, replace, unknown-shape, and extendWithHandlers tests.
