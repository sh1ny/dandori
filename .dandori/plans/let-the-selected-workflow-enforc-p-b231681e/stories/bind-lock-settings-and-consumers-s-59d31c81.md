---
format: 3
id: "s-59d31c8129db8301d7444070b1f85c41"
kind: "story"
status: "open"
summary: "Bind lock settings and consumers by format"
parent: "e-bd79616a3986c95ee9715e24479f91d8"
depends: []
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#patches","p-b231681eeca32feb60a5f7092b291df2#changes","p-b231681eeca32feb60a5f7092b291df2#comparison"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:18:15Z"}
seal: {"metadata":"b0e386d368c84a1d34eb0f026354e2132de1003577eea11f4880d9ad6f3f63bb","structure":"bcb0571e9a13060f347cd773749b1aabd3b0d52afc230717368d9546f6213ab5","Scenario":"57bfb49f4c85f8bbb8980b288064f90cc5a1c061d9b14e408dcbb2ba7c7281ca","Acceptance":"0874dc4a579636e1ae9e91e9be4d4405766aec4eba78b771768d3deaf8408c22","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind lock settings and consumers by format

## Scenario

An author patches one format without changing the others. A workflow with its own guard names does not inherit the shipped pairing rule.

## Acceptance

- Decode and validate the selected fragment and all bindings before providers. Cover every changed answer in Design#changes and document the author fixes.
- Existing graph and waiting calls still work. Live commands, approval and replay retain the captured proofs, comparisons and gate outcomes without migration.
- Finish this story on its reviewed code before starting the graph and guidance story.

## Notes

None.
