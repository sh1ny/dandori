---
format: 1
id: "s-7f46506c923f4d46b9f5a82a06621653"
kind: "story"
status: "done"
summary: "Run development commands with the same SDK and test safeguards on all three platforms."
parent: "p-65ad816e95fc4c97b4ab0269df528f39"
depends: []
design: ["p-65ad816e95fc4c97b4ab0269df528f39#development","p-65ad816e95fc4c97b4ab0269df528f39#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:39:17Z","reason":"Both contributor-checkout tasks completed, reviewed, and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"a4f727fd96c639107843afd14fe1f08a09a64c43cae90e59763b997949942497","structure":"57d4f942332c215ded408fe115da5b5f2db76eee3d5aa0de6f1580b87a477dd6","Scenario":"d5c59e82cae95a7b3df6bf962ec3353edebd0931b1e61e0cf5acf999c9aebc22","Acceptance":"d659b149573f450c03ecb5c0a958a66f4eae9c7adde58a561a69199acf8ba4cf","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Set up a contributor checkout

## Scenario

A contributor checks out the project, runs setup and works on one test without installing Node or starting the full suite.

## Acceptance

- Setup installs the selected development skills. Contributors can analyze, format and run a targeted test through mise.
- CI exercises the full suite on Windows, macOS and Linux.

## Notes

None.
