---
format: 1
id: "t-c33fe07f02604a4e9ed56d7f143b205c"
kind: "task"
status: "done"
summary: "Resolve a pinned manifest into two local skill directories and preserve local edits."
parent: "s-7f46506c923f4d46b9f5a82a06621653"
depends: ["t-e00dfc3159514db6b404ea4a63db8a75"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#development","p-65ad816e95fc4c97b4ab0269df528f39#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:38:37Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:38:48Z","reason":"Implemented in commits f7984c9, 2cb96c7, and 814fe15 and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"a5916100810e39626488b6ba172faedda0af6208cc873648802b0bc4aa241c74","structure":"b44306375f07339958e59e0dc6ced3dfa190f11dddb7fc7f137089ebebf16fb4","Work":"021aa01461925935ce0abbc9943d6b7ef972438755390255f7c8653891d70d78","Acceptance":"965d4dcc2767578035f6398b21a8229d98682df15ee852a07a0378190790e3fc","Notes":"e4193d3fa7ed879a8c8d3a0ac3ef3eb7cf59c4bdf23e392fb049ba555b410857"}
---
# Install only the selected Dart skills

## Work

Commit tool/dev-skills.json and implement tool/install_dev_skills.dart. Fetch the reviewed official commit with Git, check its ID and use the same installer for the two local destinations. Keep the upstream license. Do not use npm.

## Acceptance

- An isolated checkout fixture installs only selected names and the license into both destinations. A matching stamp skips fetch.
- Refuse a wrong commit, missing entry, escaping path, unsafe link or local modification. Preserve unrelated files and clean up temporary checkouts on failure.

## Notes

Astra owns the locked tests in `test/skills_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
