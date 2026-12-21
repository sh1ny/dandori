---
format: 1
id: "e-407b928e02414332b768472275c9109a"
kind: "epic"
status: "done"
summary: "Use a local Dart CLI to approve a proposal and finish its work without direct record edits."
parent: "p-65ad816e95fc4c97b4ab0269df528f39"
depends: []
design: ["p-65ad816e95fc4c97b4ab0269df528f39#records"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:42:34Z","reason":"All three stories under this epic completed, reviewed, and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"60791a53c082a43c307bc838bf18d505f01049cd8f9e90539966194719f5bdfb","structure":"c2a76c50181e1b827da3dc805cde4f27b84c5bc2e2e9b36cb6b26bae27a72aeb","Outcome":"0acda5075c78f746b8af6c48d3c3e15b6282af55100c54c0e11f1a063a50208b","Acceptance":"52577fbc2552aeefb3a83ca4220b33e8d93f9d073dd92173f365b7ed2e01e10f","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Take one proposal through local execution

## Outcome

A person and an agent can take one plan through review, acceptance and completion in a local Markdown store.

## Acceptance

- A plan with one direct task can finish through the CLI.
- A deeper plan returns the correct design blocks and names the people who can close each parent.

## Notes

None.
