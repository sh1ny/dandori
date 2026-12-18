---
format: 1
id: "t-e1d35c1b8e7e4760b32c628bd065282a"
kind: "task"
status: "done"
summary: "Use project locking and atomic replacement across platforms."
parent: "s-cecd9a58915d45d29ba7360015af960b"
depends: ["t-d5776d1d0129440f8c1ddc61ae4e16ca"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#store","p-65ad816e95fc4c97b4ab0269df528f39#seal","p-65ad816e95fc4c97b4ab0269df528f39#markdown"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:44Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:46Z","reason":"Implemented in commits c3ed780, 078b607, and e354b78 and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"7f30934d26aded4fb3ca4c20454ac8509ddbced74216db5a38d0d562b321b3ad","structure":"d6aa35f92e2d079e84166560f0d315c83d288fcfa5eb4458b65a955464e25447","Work":"a6f5e6c59803b47977f395d588548437e1d800d754bf1345d0d6117717a5542c","Acceptance":"c1afaf8191cee5dd0f42bfa5b2fe660d50be657d7c61a9a54edc9d2321b08335","Notes":"35093bb125e5a0c4d3c34ce025b62f177cc07f71293d44fcf00b91d1f3494e55"}
---
# Persist conditional Markdown writes

## Work

Implement the local store and root discovery. Keep path validation and OS errors in the adapter.

Give the store a `DocumentCodec` for reads and writes. Use `MarkdownCodec` as the local default and obtain item directories from `KindSpec`. Keep file operations separate from document parsing and workflow decisions.

## Acceptance

- Records appear in the correct folders. Reject duplicate or misplaced records, wrong casing and links outside the root.
- A second process encountering the project lock gets exit 3. A stale revision does not overwrite a newer write.
- On Windows a sharing violation returns exit 3 and preserves the original bytes. Failed replacement leaves no temporary record.
- The adapter delegates encoding and decoding to the codec. It resolves paths from the workflow without maintaining its own list of kind directories or transition rules.

## Notes

Astra owns the locked tests in `test/storage_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
