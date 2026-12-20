---
format: 2
id: "t-b8af3bf5e537ec600165cec38a9ce5b8"
kind: "task"
status: "done"
summary: "Pin and bundle the default entry skill and release the people-first documentation with prime."
parent: "s-efb56adfd3e7ac849ce0695ef6852202"
depends: ["t-305f5f04360f4d148d360d16627d359c"]
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification","p-825ef79f119e8328158b71508eaf66a2#installation","p-825ef79f119e8328158b71508eaf66a2#guides","p-825ef79f119e8328158b71508eaf66a2#integration"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:10:21Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:57:01Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T15:07:50Z","reason":"Shipped pinned dandori entry skill in default.yaml and default_workflow_bundle.dart, rewrote README and docs around people-first phrases and terminal owner decisions, added docs/for-agents.md; verified CI green on run 50641152967 (a051c4b)."}
complexity: "involved"
seal: {"metadata":"22c9020506c0d250bcf1113b43e67a9383bd2ab5513258596a3f7b3aa8078ec1","structure":"d14a859f69dada6b635ff50e30cb6d370d45763b8f6828e839c74d10485449be","Triage":"1dc9ab8a4041559b0e6c595fbdca6df654c9b301c74e871a01a12292b8528d92","Design detail":"8339d9184329f1ccd69bf64a6b4123d2c4eaadaf3cb6257b59c68e7b7e7822ff","Work":"2ddf7634541abbee23bb58fa5b9b545795bfe47c98a68ea81c946852fb849f10","Acceptance":"49e3cb65d6dddd1d9a9270d398c7c609f7d69453cc97f582721614628d872793","Notes":"6f5730649693eb3883567d03ecea030543ec743e8ae8303511546b162396c8e9"}
---
# Ship the entry skill and people-first guides

## Triage

components: yes | lib/workflows/default.yaml:52 | Bundle, setup and guides must agree.
state: yes | lib/workflows/default.yaml:52 | The effective skill pins change.
concurrency: no | lib/workflows/default.yaml:52 | Publication is covered by the existing journal.
boundary: yes | lib/workflows/default.yaml:52 | The agent starts from a shipped skill.
volume: no | lib/workflows/default.yaml:52 | One extra default skill.
harm: yes | lib/workflows/default.yaml:52 | Wrong guidance could suggest accepting on behalf of a person.

## Design detail

context: Phase skills do not provide a general entry route.
decisions: Pin the entry independently; no new state binding.
interactions: Route to prime, then show, the current skill and next when selecting work.
state: Repin and regenerate the default bundle; respect custom packs.
limits: No prose or help matching in CI.
verification: Check shipped pins and installed bytes on CI; release maintainer walks the guide separately.

## Work

Ship dandori/SKILL.md for the four trigger intents. Cover missing identity, independent review, refusals and owner handoff. Update README, docs entry, install, first-run, usage, recipes, commands, roadmap and separate For agents page per guides. Include local hook controls and the difference between development and project setup. Keep executable examples in shipped resources. Coordinate release after both parallel readers and the manual walkthrough.

## Acceptance

- The default entry pin installs once per selected root; custom workflows install only effective skills. No phase binding changes.
- The people-first guide covers phrases, displayed outcomes and personal decisions, including CLI bootstrap, CI and removal. Manual release gate only, never a prose test.

## Notes

Baseline: test/prime_entrypoint_test.dart. Follow the epic review and release gates.
