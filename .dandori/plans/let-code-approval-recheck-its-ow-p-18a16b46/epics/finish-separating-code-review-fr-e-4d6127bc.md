---
format: 1
id: "e-4d6127bcc178a2f6bd17cd9cb1b33d51"
kind: "epic"
status: "done"
summary: "Keep review decisions with the selected workflow."
assignee: "sh1ny"
parent: "p-18a16b46693eacdc26662604722a1a42"
depends: []
design: ["p-18a16b46693eacdc26662604722a1a42#modules","p-18a16b46693eacdc26662604722a1a42#limits","p-18a16b46693eacdc26662604722a1a42#split","p-18a16b46693eacdc26662604722a1a42#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T01:57:23Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T12:29:58Z","reason":"The single story s-29ebb1c9 is done: it passed code review in round 2 on 8b2c74a, and CI run 51776446141 passes on Ubuntu, Windows and macOS. The branch is 167 KB, under the 369 KB stop. The eight import exceptions and the ownership split are kept, and part III is left out."}
seal: {"metadata":"34835a1bfc9232cca33af7fffff051ee679cf4deaf4c56331e4b01fc1fe1eea6","structure":"761346d446b918b589ad8c2624832c5865f109b04907d792b869dd2388e8bd2f","Outcome":"8ce119cb8fc24fc82271672ff40a4caee17fb97a3c133a239952b8ad55a1c96f","Acceptance":"eb886d23c0712135680f61476055767e5b0706b9b00a371c465e869275fe2683","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Finish separating code review from the engine

## Outcome

The check that prepares an approval decides whether to recheck it. Core knows no code review subject or rule.

## Acceptance

- Deliver the single story within Design#limits. Keep the eight exceptions and the ownership split in Design#split. Leave part III and later work out.

## Notes

None.
