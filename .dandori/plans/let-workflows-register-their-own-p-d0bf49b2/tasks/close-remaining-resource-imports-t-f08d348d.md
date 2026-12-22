---
format: 2
id: "t-f08d348d1ebdae6c67ac38fdafe73b0b"
kind: "task"
status: "done"
summary: "Close remaining resource imports and enforce the dependency guard"
parent: "s-81e0d4c17d4d15335a1025d8e6d7544a"
depends: ["t-990d2dbed89c4c89635f2038cd38029f","t-7a910d582707fc4346cbd0b34d8a2710"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:28:19Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:42:43Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:28:09Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T09:51:50Z","reason":"Commits 39149cb and b006b1b: host-injected schemaV1Bytes and bundledSkills close all remaining core bundle imports, all 5 seam_import_test cases pass, PR review clean, CI 51022948948 green on all three OSes."}
complexity: "involved"
seal: {"metadata":"2e5dc9e4fd411bf7610820d7b93489f20eefd0d6344e1bae77aea3a5fcff9cd0","structure":"1ca5f6add96c3864d7d446271faa8092fa76bc47dc8906c801976ea13db40192","Triage":"b249fc583aec04a87c41d66e08369d69eed2eaf74e1b11bb1845f6ab39f99f13","Design detail":"e74e9e607831531963a0b9da031373f0b28696486432dae1c2e7161bd6a8aef6","Work":"02423d6f3ff7ee0697acc583c739166ae7329667f9bcf449fefc807cd3160d8c","Acceptance":"69b22d2611c232c1e846c8441802981a460f801ec130c6d2004505f61bcbf636","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Close remaining resource imports and enforce the dependency guard

## Triage

components: yes | lib/src/workflow_loader.dart:11 | Both the loader and skill resolver currently import generated resource data.
state: no | lib/src/workflow_loader.dart:11 | The guard examines library directives, not record state.
concurrency: no | lib/src/workflow_loader.dart:11 | No writer or provider participates in dependency resolution.
boundary: yes | lib/src/workflow_loader.dart:11 | A conditional export can cross into a host library.
volume: yes | lib/src/workflow_loader.dart:11 | Each reachable library should be parsed once.
harm: yes | lib/src/workflow_loader.dart:11 | A transitive default import could silently reinstall policy.

## Design detail

context: The preceding host split leaves schema and skill resource edges to check.
decisions: Supply bundled bytes from the host without changing source paths or hashes.
interactions: Follow package and relative URIs, exports, parts and all conditional branches.
state: Track visited libraries by resolved URI to terminate on cycles.
limits: Do not allowlist a path to the shipped module or to a compatibility wrapper.
verification: Run the import guard and verify the real generic roots, not helper facades.

## Work

Finish resource injection into the compiler and skill resolver. Fix remaining indirect dependencies at their source and verify the guard covers all generic implementations.

## Acceptance

- Each execution root resolves and none reaches a host entry point, bundled default data or the shipped module.
- The synthetic conditional and part paths are detected. Bundled and replacement workflows retain their skill digests.
- Inject bundled schema and skills from the host into the compiler and resolveWorkflowSkills. Follow Dart directives, not text matches: relative and package:dandori imports, exports, parts and every conditional branch. Include a self-contained indirect export fixture.
- Traverse actual generic engine, model, compiler, checks, codec, graph, replay, discovery and prime libraries including extracted implementations. Report the full forbidden path. Review that each root still contains the execution logic and no host move bypasses the guard.

## Notes

None.
