---
format: 1
id: "t-68bba2eb3aec4379a0e42bdb3b1fe613"
kind: "task"
status: "open"
summary: "Run a complete local workflow and check actual shell input and output."
parent: "s-cecd9a58915d45d29ba7360015af960b"
depends: ["t-e1d35c1b8e7e4760b32c628bd065282a"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#commands","p-65ad816e95fc4c97b4ab0269df528f39#handoff","p-65ad816e95fc4c97b4ab0269df528f39#store","p-65ad816e95fc4c97b4ab0269df528f39#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
seal: {"metadata":"6f34d2a3aed16ad8fe2c52e268207b27416ccb6b1867eff7d2960c73513d429a","structure":"70189431ffee90d508fdd140072f40b0734610f3a53ef7c8600ddd9200df7328","Work":"a6a876e922e398e9c3420229412cc17d9e734d20745eb8b6ed59f5b1564198f5","Acceptance":"5e981749cb52884a23be56fc5da50e1008786e03c478277acb4178940127051c","Notes":"3a84e08f84bf4d9689f325f81a36c173c715266dcba86f4130c67a1c9402b488"}
---
# Exercise the installed command path

## Work

Connect bin/dandori.dart to the library, native file and terminal adapters and exit codes. Exercise one direct task end to end through the command interface with injected confirmation. Use actual child processes for pipe and path handling.

## Acceptance

- A proposal can reach done through review, acceptance, creation of a direct task and explicit completion.
- Literal file and stdin text survive paths with spaces and Unicode. Malformed UTF-8 and bad arguments fail with the right streams and codes. Piped acceptance fails.
- Plain and JSON show the same facts. Running in a nested directory finds the nearest store.

## Notes

Astra owns the locked tests in `test/cli_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
