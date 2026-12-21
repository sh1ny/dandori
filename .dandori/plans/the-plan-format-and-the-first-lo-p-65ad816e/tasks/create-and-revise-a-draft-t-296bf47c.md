---
format: 1
id: "t-296bf47c4fa1456d90a977d567afb8ac"
kind: "task"
status: "done"
summary: "Write validated drafts and import hand edits without changing structure."
parent: "s-a87aa31cb3d04924adfed90a4627f3ca"
depends: ["t-8cfaf8c6b19c41ddb0102cea995b9339"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#markdown","p-65ad816e95fc4c97b4ab0269df528f39#seal","p-65ad816e95fc4c97b4ab0269df528f39#states","p-65ad816e95fc4c97b4ab0269df528f39#evidence","p-65ad816e95fc4c97b4ab0269df528f39#commands"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:44Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:46Z","reason":"Implemented in commits aeec963 and c3ed780 and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"d3818f06faabf59e88813b4362cdddb8ab1ef118a899abe23098e5638dad9e7a","structure":"ee4ec2346e45e320bb2d52c88cbd7403126504597c5c37992b50e284585744c2","Work":"39e888f8ab38b473f2ffbb5afcc6c50624276f8b17012fbb67d3bfe4cf405b4b","Acceptance":"463b075bb9c378e100f26410e32ec75cd04ee3ff10e090b236c5566b3730cd45","Notes":"fd6fba6d7827498ca09321b439f8c3cdbe1a12d3b677be95ede5327ffea924b7"}
---
# Create and revise a draft

## Work

Create plan IDs with a secure source. Implement draft replacement, import, submit and withdraw using conditional writes and an injected clock.

Pass create, edit, import, submit and withdraw to the engine by action name. Use `KindSpec` for initial and importable states, `EditRule` for replacements and `TransitionSpec` for status changes. Parse bodies through `DocumentCodec`.

## Acceptance

- Creation records the responsible person and UTC event. Missing text and invalid headings fail before persistence.
- Replacing one block preserves its neighbors. A stale revision or preview does not write.
- Import records all changed draft bodies in one event. An agent, unchanged input or a reviewed plan cannot import. A submitted plan requires withdrawal before editing.
- The engine checks draft edits and transitions against `defaultWorkflow`. A submit runs its named structural check before persistence. Command handlers do not assign target statuses.

## Notes

Astra owns the locked tests in `test/draft_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
