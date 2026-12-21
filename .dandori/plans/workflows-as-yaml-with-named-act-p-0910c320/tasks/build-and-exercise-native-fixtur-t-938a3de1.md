---
format: 1
id: "t-938a3de13ce25ea13a402d9eed68929a"
kind: "task"
status: "done"
summary: "An explicitly mapped native binary describes, checks and acts via real pipes. A bad handshake or nonzero exit refuses without changing bytes. Warn for a grant inside the project."
parent: "s-9f7290a6ae1884e601765db4f4807559"
depends: ["t-3ad3c1e111b5fb2ca687fbd877c5bc7f"]
design: ["p-0910c320facbdc077585ae2ad576586b#verification","p-0910c320facbdc077585ae2ad576586b#plugins","p-0910c320facbdc077585ae2ad576586b#loading"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:17Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:30Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:56:33Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:56:47Z","reason":"Built native CLI and editorial fixture plugin via mise build-native in CI before test-all, added plugin.project_grant warnings and Story 4 hardening; CI run 50478664725 green on Ubuntu, macOS, and Windows."}
seal: {"metadata":"6629182c80b0480fd4940628a8283927f984c1204401c6d116ae8c91a646c7a4","structure":"291acb230493cbec67d17f8781383b7cb39b8fb993ec58cfcc3b15a615115859","Work":"17bf3c25908cf6c5ae054acf3586e89823ebbd5e9554eac769f0c14e30a1712c","Acceptance":"c2712c1ff487d0717a2a3e780375871eb038c17d65054b2516c41deb487c2d52","Notes":"b69da1fcf05a93fcaca331036a7b6109a9e4b70bf1f4aee8aedfdb8a1bc1ac0e"}
---
# Build and exercise native fixture plugins in CI

## Work

Advice 1.7: compile the test fixture to a real native executable with dart compile exe in a mise task before native cases on Windows, macOS and Linux. Use build/editorial.exe on Windows and build/editorial elsewhere; build/dandori with the same suffix convention for the CLI. No shell, PATH or script interpreter.

## Acceptance

- An explicitly mapped native binary describes, checks and acts via real pipes. A bad handshake or nonzero exit refuses without changing bytes. Warn for a grant inside the project.
- Use one isolated directory per test and await exits and handle closure. Run the full matrix only on CI. Separately run a manual read-only dandori check on the real store and report the result; tests never open real records.
- In .github/workflows/ci.yml, run the mise native build for both dandori and the compiled editorial fixture before mise run test-all on every matrix OS. No interpreter fallback.
- For in-project grants include a structured warning in JSON warnings[] with rule plugin.project_grant, provider and executable path. The native fixture verifies the working directory is outside the project.

## Notes

Astra owns the locked tests in `test/plugin_native_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
