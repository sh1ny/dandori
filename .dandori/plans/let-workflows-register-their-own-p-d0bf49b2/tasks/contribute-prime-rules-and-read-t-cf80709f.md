---
format: 2
id: "t-cf80709fdabfeadf014debda9c5dae62"
kind: "task"
status: "done"
summary: "Contribute prime rules and read labels"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-6afb2baa072be09e47194bd3ba12d33e"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:45Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:54:01Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T00:45:26Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:42:35Z","section":"Acceptance"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T08:53:21Z","section":"Notes"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T08:53:27Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:05:59Z","reason":"Commit 438d545: read actorRole projection and seek_independent_review module prime rule complete, PR review clean, CI 51016193269 green on all three OSes."}
complexity: "involved"
seal: {"metadata":"681f24fbcb0bda9f05b1959a56a589051d489158893bc4c32ed71db45d866678","structure":"86072b16813989a7eeffe35f3b041413596f501eff20c36da2d787b307f67de3","Triage":"3ffc9d189819023b9cafdf9a36f1964d7aa826faf64c7866df9a69b3f97fee59","Design detail":"57f06e47a2cd7b64fe4080a1478a2879cb2b4aeda4fe9113e55b3de22fbf5a14","Work":"b5068955dfac054589c685d4ccc24ee0da6369d93d4307e0baf9609ee6174a50","Acceptance":"26e653848981b13dbcfc4d0c7fbde25d17ef5c298bab26c9447eba7de6d78777","Notes":"a77fb598161f3cfebc5fce8b7cfafc1799063966fdfd8dcb59758f3c8524c42c"}
---
# Contribute prime rules and read labels

## Triage

components: yes | lib/src/prime.dart:233 | Project registered actor labels and anchored workflow-wide rules from the actual bindings. Keep the absent store, empty store and compact session paths consistent.
state: yes | lib/src/prime.dart:233 | Reuse the selected graph without changing it.
concurrency: no | lib/src/prime.dart:233 | Read one immutable view without starting another writer.
boundary: yes | lib/src/prime.dart:233 | Independent review occurs once only when required. An editor gets the registered label. Session output excludes arbitrary descriptions and respects the byte cap.
volume: yes | lib/src/prime.dart:233 | Visit only the required declarations, records or source paths.
harm: yes | lib/src/prime.dart:233 | Wrong guidance can misdirect an owner decision.

## Design detail

context: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context
decisions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions
interactions: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions
state: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state
limits: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits
verification: p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification

## Work

Project registered actor labels and anchored workflow-wide rules from the actual bindings. Keep the absent store, empty store and compact session paths consistent.

## Acceptance

- Independent review occurs once only when required. An editor gets the registered label. Session output excludes arbitrary descriptions and respects the byte cap.
- For a module read, project the role from the selected YAML readCommands binding, not from module code. Reject undeclared roles before execution. Preserve legacy workflow defaults (item 607).
- Refuse a prime rule with an unknown anchor at load, even without a store. Report modules.unknown_anchor and the offending anchor.
- Require a nonblank registered actor label for new reads, never a returned field. Both shipped packet reads use reviewer. Plain, JSON and session share one ordered rule result in _formatPrimeResult and _renderSessionBrief, including absent, empty and live stores.
- Move seek_independent_review and its wording out of core. The shipped workflow hook inserts it once after follow_skill_and_checks only for compiled independent-review check bindings. Neither selection nor a command name suffices. Expose no review flag.
- Require unique safe rule IDs, plain text and existing core anchors. Refuse duplicates at load and preserve declaration order at shared anchors. The 8192-byte session contains only safe registered rule IDs and compact data, never descriptions or record prose.

## Notes

Also in this task (from 43611f4 PR review): rename ActiveReadOption.hasCodeSubmission to hasProjectedChoices, move the read choice label (reviewers:) out of core discovery.dart onto RegisteredReadStep.choiceLabel, and audit Story 3 changes in discovery.dart, engine.dart, prime.dart, and core/ for any remaining default-workflow names or wording.
