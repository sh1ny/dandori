---
format: 1
id: "t-d373f00ce0f39c0996d85638d1b11cb7"
kind: "task"
status: "done"
summary: "Generate the review packet from a workflow read step."
parent: "s-b9e0d5dd45926796ee45ede81b02b9c4"
depends: []
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#rounds","p-df2e940137f2e6eb769d669433a77e72#diff","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:25Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:41:46Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:49:09Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:00:23Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:03:35Z","reason":"Registered reviewPacket read step, withReadCommands, and versioned kind lookup; test/review_packet_test.dart and regressions pass."}
seal: {"metadata":"63ba9ef05d490167169cb3d4b0854a94dc7cd82fd640a10f763aafb5efbe5131","structure":"18b62225a2c066297b4ce8966866b8c6edd08affcbaae6c12a038062834d5904","Work":"cd1deb9b1a27f31cf035161247c8855a73d4fff805fae68ba50cfd72f3e9a81b","Acceptance":"2cb0e74fd0d0398d6a11b9329409293cf524a06d349698f53b07650c3c1bfc74","Notes":"1f76f651112d1e5858315b39735aa5ecf8d6cac455b907dd57a33392fe6346f7"}
---
# Generate the review packet from a workflow read step

## Work

Register the default review read step. Support versioned plan lookup and a first packet for an existing format 2 review fixture. Keep creation on the old path until the final integration change.

## Acceptance

- Round one returns the ID, revision, submit position, round and addressed text without Notes in plain text and JSON. Reading never writes.
- A custom workflow can rename the read command without keeping an alias. With no step the engine reports exit 2. The default step refuses format 1 and non-review states with exit 1.
- A custom format 2 plan without a review read step, report checks or Risk section can be created, submitted and passed with plain `--review TEXT`. The engine stores no report and requires no Risk field.

## Notes

Astra owns the locked tests in `test/review_packet_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.

The packet contract uses `lines` for round one, `diff` for later changes and `findings` for earlier issues with IDs. Address each line with `unit`, `line` and `text`, plus `side` for changes. Bind `review` to the registered `reviewPacket` read step. The generic `withReadCommands` API replaces the command bindings, not the registered handlers.
