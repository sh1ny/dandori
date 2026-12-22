---
format: 2
id: "t-22f61cdbda41c16de0ace2e7db65ece8"
kind: "task"
status: "done"
summary: "Register packet and verdict handling"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-bdaa41290960eda507f932bf3bc12993","t-7bb777bc4ab4bc2d66c8299da114603f"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:27Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:27:45Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:27:48Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:53:47Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:41:15Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T04:55:48Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T05:20:18Z","reason":"Moved plan review packet and advice to lib/src/modules/default/plan_review_packet.dart, reviewers and verdictRole into shipped default extension slots, isolated proposal state and shared finding policy in triage.dart, and addressed PR review 6453399976 at 6d0658a (PR review 6453538457, CI run 50979116381 green on ubuntu, windows, and macOS)."}
complexity: "complex"
seal: {"metadata":"32d6c87ed39a397d10599af2a8b22de663aad60565f92d92844e830368098ace","structure":"d42f682e6c370acbfb503776350e266d4b267db1a6f1c961ff077545890414a0","Triage":"a44efc0389d4b3f38388d2ddfbd598035568c6fd985889f00492efea5efa68fb","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"c600b71784841c4023b87badb0519648e85f0a5dc422c913de909c68ff0bc5bd","Acceptance":"b41c4184ef6d98aca8620f977baa2bb1986e94b1354f20b5ad3e6f2044a22620","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Register packet and verdict handling

## Triage

components: yes | lib/src/review.dart:808 | Move plan packet reads, distinct-author checks, verdict roles, advice and live and replay folds to the shipped module. Separate shared proposal state from the host.
state: yes | lib/src/review.dart:808 | Preserve event positions and resulting locks.
concurrency: no | lib/src/review.dart:808 | Read one immutable view without starting another writer.
boundary: yes | lib/src/review.dart:808 | Renamed evidence and legacy reports still work. Self-review, bad citations and unresolved blockers refuse without writes. Change and plan histories retain their locks.
volume: no | lib/src/review.dart:808 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/review.dart:808 | Inconsistent replay could authorize an invalid pass.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Move the packet reader and advice behind shipped registrations. Isolate proposal state and shared finding policy so release and code review do not import the shipped module. Leave report validation and the verdict fold to the dependent task.

## Acceptance

- The packet and advice implementations live under lib/src/modules/default/ so the import guard covers them. The dependent verdict task completes that same placement for report validation and the verdict fold.
- Legacy and renamed packet evidence, question data, citations and advice IDs reach the reader and approval preview without changing locks or launching a provider.
- Move Workflow.reviewers and transition verdictRole into shipped extension slots. Do not expose those fields through callback workflow or transition views.
- Register reviewPacket, reviewAdvice, distinctReviewer and noBlockingQuestions in the shipped module. Both packet reads declare reviewer. Keep actor independence separate from actor vocabulary. Share the finding and blocking policy with code review, not a copy.
- Use the same merged round settings in both verdict consumers. Keep existing code, proposal and test-lock handlers registered unchanged in the shipped module and absent from core-only selection. Do not change release handling.

## Notes

None.
