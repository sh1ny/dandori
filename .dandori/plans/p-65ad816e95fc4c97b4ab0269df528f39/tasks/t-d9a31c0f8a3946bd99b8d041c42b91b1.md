---
format: 1
id: "t-d9a31c0f8a3946bd99b8d041c42b91b1"
kind: "task"
status: "done"
summary: "Keep title, metadata, history and ordered Markdown sections intact across a round trip."
parent: "s-615b07599dd64eb0ac2dd8aabcd50318"
depends: ["t-c33fe07f02604a4e9ed56d7f143b205c"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#records","p-65ad816e95fc4c97b4ab0269df528f39#markdown","p-65ad816e95fc4c97b4ab0269df528f39#seal"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Notes"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:39:30Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:39:32Z","reason":"Implemented in commits 6f0de7c, f7f74d7, and 8626c8a and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"b0f7f5bf98bce82654e2a54bdb7588e5d17861bb51f90b74c85d615b2d260b0b","structure":"ac3c57d764b0f169b45ec89301de0f629e5d49c7b63acfac5fd6b8db45708d60","Work":"ed982666ba468b4328c18a944706d4262caf61e5342c8486579f70a20fea3f3c","Acceptance":"2f362aa596f989acaec28394205a68ebdfd78915e83439ba7964b48dc6a3fb06","Notes":"a3f23a1fafffc985cd8bc9171ecf92afe16d6fea583b3bad12608865d1f700e6"}
---
# Parse and render the four document kinds

## Work

Implement the Markdown codec. Keep seal data out of the neutral record. Use normalized text for revision hashes.

## Acceptance

- All four kinds round-trip with the required order, types and final newline. CRLF and LF yield the same revision.
- Reject malformed front matter, bad field types, missing sections, invalid list lines, duplicate design keys and unclosed fences. Ignore headings in fenced examples.

## Notes

Astra owns the locked tests in `test/format_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.

Keep `MarkdownCodec` behind `DocumentCodec` in `lib/src/codec.dart`. Read kind and section rules from `defaultWorkflow` in `lib/src/workflow.dart`.
