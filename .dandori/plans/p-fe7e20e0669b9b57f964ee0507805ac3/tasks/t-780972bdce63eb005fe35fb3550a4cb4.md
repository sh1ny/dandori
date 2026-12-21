---
format: 2
id: "t-780972bdce63eb005fe35fb3550a4cb4"
kind: "task"
status: "done"
summary: "Counts include closed descendants and zeros. Custom and root-only workflows control headers."
parent: "s-11cf5a0be2baceadb83a9fffbf561472"
depends: ["t-e821a658b74d52998e30b0a51819385a"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#index","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:53Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:52:38Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:52:40Z","reason":"Implemented pure workflow-driven index renderer in lib/src/store_index.dart; test/readable_index_test.dart passes."}
complexity: "involved"
seal: {"metadata":"ec39cb6fa3313b78b078875febcccb11f07b354a7640bee6aa8e745c60dc11f9","structure":"eacdee68e71ab738fb0982f5f04bae20429cb7bd5d66f19efe9e40143d3ef6d4","Triage":"2d2bd5e5c95765a49bf7a45d7f8f89f850bba4c1e07f9f09e92591d9faf02e21","Design detail":"f58f00f61ef9626fb1ba161ae058659d9ff09f950ddea9ee8b0cdb24c0144974","Work":"faa3096ec58679dd2c36a4a33272516a600775aace6b7796eb1c7f57d3388218","Acceptance":"33be121b9f135fa1b3846b7a32a98fbce157f923539904a5a99c6170ae7c5301","Notes":"9cd204fc367225e70c11245e96abf134829d7843624dbb657a7b043e82d70dd6"}
---
# Render root links and workflow counts

## Triage

components: yes | lib/src/discovery.dart:244 | Coordinate lib/src/discovery.dart with the project snapshot.
state: yes | lib/src/discovery.dart:244 | A hardcoded kind can misreport work in another workflow.
concurrency: no | lib/src/discovery.dart:244 | Use immutable inputs.
boundary: yes | lib/src/discovery.dart:244 | Counts include closed descendants and zeros. Custom and root-only workflows control headers.
volume: yes | lib/src/discovery.dart:244 | Bound work by inventory size and ID length.
harm: yes | lib/src/discovery.dart:244 | A hardcoded kind can misreport work in another workflow.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Render deterministic LF Markdown from the graph and actual paths. Escape untrusted cells and links, include UTC creation dates, sort by ID and count all descendants per declared non-root kind.
interactions: p-fe7e20e0669b9b57f964ee0507805ac3#interactions
state: p-fe7e20e0669b9b57f964ee0507805ac3#state
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Compare generated data on custom and default fixtures and check link targets.

## Work

Render deterministic LF Markdown from the graph and actual paths. Escape untrusted cells and links, include UTC creation dates, sort by ID and count all descendants per declared non-root kind.

## Acceptance

- Counts include closed descendants and zeros. Custom and root-only workflows control headers.
- Compare generated data on custom and default fixtures and check link targets.

## Notes

Baseline: test/readable_index_test.dart. Follow the module boundaries and workflow independence in the accepted design.
