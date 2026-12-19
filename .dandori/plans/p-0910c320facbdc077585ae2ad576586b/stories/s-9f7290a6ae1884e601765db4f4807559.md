---
format: 1
id: "s-9f7290a6ae1884e601765db4f4807559"
kind: "story"
status: "done"
summary: "Standalone and package defaults agree, including outside the repository."
parent: "e-59115aad62a17deb1223a0c58bf3d72b"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:14Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:57:03Z","reason":"Completed Tasks 14-15 (workflow_native, plugin_native); full CI matrix green across Ubuntu, macOS, and Windows (run 50478664725)."}
seal: {"metadata":"964f66b442f4065b59deccd792913254742152c12231b08c4c62ba8e0e81045f","structure":"bace2e97d7e4c7859e80fb74be0b91ac94d5ec6afceed0f97e3daba9b0fa182e","Scenario":"a6a7b34f4f200f013e941f81ef83ba7e34687cdd76da41bddddb1d4f3b4c0cda","Acceptance":"90fa205bea0584342a1d1ca9b9d3aefd4cf0cda50778c6107bc1dc573b193602","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Verify package and native CLI behavior on all platforms

## Scenario

An installed command runs outside the checkout with project layers and real plugin binaries.

## Acceptance

- Standalone and package defaults agree, including outside the repository.
- Native pipe and lock behavior works on Windows, macOS and Linux.

## Notes

None.
