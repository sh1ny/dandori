---
format: 1
id: "s-cecd9a58915d45d29ba7360015af960b"
kind: "story"
status: "done"
summary: "Keep local records consistent across concurrent commands and expose the CLI on three systems."
parent: "e-407b928e02414332b768472275c9109a"
depends: []
design: ["p-65ad816e95fc4c97b4ab0269df528f39#store","p-65ad816e95fc4c97b4ab0269df528f39#commands"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:42:14Z","reason":"Both local-store and native-CLI tasks completed, reviewed, and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"ffb2070e3520d7c8b9516cfd9d6c843916f30f1c18d41ea99045d907113ab95f","structure":"4b63d4e04c3d3bbf668375c724bfd22476e7863ea89aa245384ad8f5215192ee","Scenario":"30877457c8a0f95311a654c702add7f9954d4b02c63bb333d94b88d7cfb358f0","Acceptance":"f009796ddde98253bc6c67199551ae1ab107f17267c943ea6d01f741fec2af04","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Use real Markdown files from a shell

## Scenario

A contributor uses a checkout with spaces in its path. A second writer must not overwrite newer changes.

## Acceptance

- A CLI consumer can supply literal text through stdin or a file and receive plain or JSON output.
- A failed or competing write leaves the original bytes intact.

## Notes

None.
