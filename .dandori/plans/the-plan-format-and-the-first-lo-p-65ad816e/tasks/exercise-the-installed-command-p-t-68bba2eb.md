---
format: 1
id: "t-68bba2eb3aec4379a0e42bdb3b1fe613"
kind: "task"
status: "done"
summary: "Run a complete local workflow and check actual shell input and output."
parent: "s-cecd9a58915d45d29ba7360015af960b"
depends: ["t-e1d35c1b8e7e4760b32c628bd065282a"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#commands","p-65ad816e95fc4c97b4ab0269df528f39#handoff","p-65ad816e95fc4c97b4ab0269df528f39#store","p-65ad816e95fc4c97b4ab0269df528f39#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:49Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:51Z","reason":"Implemented in commits bbf227f, 078b607, and e354b78 and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"90caf4f006f23d854fb7018597ca1d0396dde80ce3d13265df38d81b28b7391e","structure":"70189431ffee90d508fdd140072f40b0734610f3a53ef7c8600ddd9200df7328","Work":"0843c26de35aa45623f6b47c1d10edd4eef3608c395a410f959128b591ee05e1","Acceptance":"670c028def1fc370ae84176de97ac0666111f9952c9ad5583272969eff5675de","Notes":"3a84e08f84bf4d9689f325f81a36c173c715266dcba86f4130c67a1c9402b488"}
---
# Exercise the installed command path

## Work

Connect bin/dandori.dart to the library, native file and terminal adapters and exit codes. Exercise one direct task end to end through the command interface with injected confirmation. Use actual child processes for pipe and path handling.

Keep command handlers thin. Pass the workflow action name and parsed arguments to the generic engine. Supply `defaultWorkflow`, the Markdown implementation of `DocumentCodec` and native adapters at startup. Do not load plugins or user workflow files.

## Acceptance

- A proposal can reach done through review, acceptance, creation of a direct task and explicit completion.
- Literal file and stdin text survive paths with spaces and Unicode. Malformed UTF-8 and bad arguments fail with the right streams and codes. Piped acceptance fails.
- Plain and JSON show the same facts. Running in a nested directory finds the nearest store.
- CLI commands and in-process callers use the same engine for status, edit and named checks. The CLI handles arguments, streams and exit codes without a second set of workflow rules.

## Notes

Astra owns the locked tests in `test/cli_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
