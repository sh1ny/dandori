---
format: 1
id: "s-615b07599dd64eb0ac2dd8aabcd50318"
kind: "story"
status: "done"
summary: "Check the format, resolve cross-record links and return focused context."
parent: "e-407b928e02414332b768472275c9109a"
depends: []
design: ["p-65ad816e95fc4c97b4ab0269df528f39#markdown"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:23Z","reason":"All four read-and-find tasks completed, reviewed, and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"146bf155e3a19f0162cc39219411973466fc323f6edeb1fde2b3ed7dc0cfdcd5","structure":"45371cccaa2e49f92513c48a93fafd321b9ac2f3c404fa4c40c429d2a5a24d06","Scenario":"9c7ce1ad81a30a13b3e115354691911036ffb5b3ba63f946508424f5a87a3bcd","Acceptance":"7cbfe623dac07c753b5e75772644aa3bd5d49ab16e75b7c14bb87bbc55d13b9b","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Read and find valid work

## Scenario

A reviewer checks a store, finds an item by title and uses a short ID to read its criteria and design.

## Acceptance

- An invalid file or graph yields a located diagnostic.
- A valid query returns matching records in tree order without loading unrelated design text into the handoff.

## Notes

None.
