---
format: 1
id: "t-d9ca91fb18f59f50a42a538590419f06"
kind: "task"
status: "done"
summary: "Replay review evidence after reopening the plan."
parent: "s-c8e68d859c718f86c5859e215cecd71e"
depends: ["t-29396c8e9dd09f9e5d98e87af3228b0c"]
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#rounds","p-df2e940137f2e6eb769d669433a77e72#verdict","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:29Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:14:31Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:15:25Z","reason":"Verified full review history replay (snapshots, citations, diff scope, verdicts, pass locks, mixed format 1/2 stores) and added BOM/round-2 replay tests; test/review_replay_test.dart and test/review_replay_extra_test.dart pass."}
seal: {"metadata":"097873fef73271ad60d46e842b54b3aee0cc909b00796863d6c69bf232a6683d","structure":"a121b289c7da4c59de098c707b8060bb66ab1e6c4343322707a65326737d1e90","Work":"e64e2620b302bb624092d997940c9d1d8b9c7cf6da09312497cfe2070d9ae206","Acceptance":"2d186d7afac688f53891b2420822aedeb25046c6286e28834fc7eee273966cc9","Notes":"0d1b3245322dd505ae596d8f2e9bc6ceac1888472300307ade75fa09a5399741"}
---
# Replay review evidence after reopening the plan

## Work

Check sealed reports through default workflow replay, including historical snapshots, citations, verdicts and pass locks. Preserve format 1 behavior in mixed stores.

## Acceptance

- After a codec round trip, check and review use the last completed snapshot. Invalid history fails even with a fresh seal.
- A sequence of twenty rounds stores one nonrecursive snapshot per verdict. An existing format 1 plan can still pass, accept and own a task.

## Notes

Astra owns the locked tests in `test/review_replay_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
