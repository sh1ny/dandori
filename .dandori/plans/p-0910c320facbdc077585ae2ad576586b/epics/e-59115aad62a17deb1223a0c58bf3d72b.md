---
format: 1
id: "e-59115aad62a17deb1223a0c58bf3d72b"
kind: "epic"
status: "done"
summary: "CLI guidance identifies the responsible actor and revision."
parent: "p-0910c320facbdc077585ae2ad576586b"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:44Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:57:18Z","reason":"All 5 stories and 15 tasks completed; full CI matrix green across Ubuntu, macOS, and Windows (run 50478664725)."}
seal: {"metadata":"154fcbe181f8cc599aef913948056e461dcc67a1da2519f298ffcda2c703accd","structure":"0214f1691c7736a8720af539e00b802bd0c2fabb9988d2c63da2efa0eda16a7c","Outcome":"f641dc63c00403b1d373055f1b880edd5919faed18584b8d2f62dd6e0abe950a","Acceptance":"c9592da73d7fd0705ba541df2aea7b8b01f9e5bcb0bd0ae43fb6a00046761173","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Run the shipped and replacement workflows through one public engine

## Outcome

A maintainer can change a rule without rebuilding Dart, or replace the workflow entirely. Preserve the existing store and require explicit trust before launching code.

## Acceptance

- CLI guidance identifies the responsible actor and revision.
- The same engine loads the packaged default and a chapter workflow, applies ordered patches and commits bounded transitions atomically.
- Only granted providers run; invalid rules and failed calls cannot write records.

## Notes

None.
