---
format: 1
id: "s-8b42685f623e112f6d5104283b87b266"
kind: "story"
status: "done"
summary: "Composition is ordered and atomic. A committed event identifies one legal edge and consumes the correct budget."
parent: "e-59115aad62a17deb1223a0c58bf3d72b"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:58Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:30:34Z","reason":"Completed Story 3 tasks t-912f793b, t-c54e96ab, and t-4d46c6ad; workflow_patches_test (+14), workflow_graph_test (+13), workflow_actions_test (+20), and default_yaml_test (+14) all pass."}
seal: {"metadata":"cfc677bbc595ceaf6de7d59a151d676333824ddbedcf8e43441516977db87e64","structure":"6b87ca7ca338bd2444024c4c5af0866367c63ed714759500fdcfbf33c7767d8f","Scenario":"b55e1cacf0969c17c14769443e8c079063194c0bf608edd7eb0013b7324d9c11","Acceptance":"48bc18b04c275f0b299db8779b02f160bc3eb74440add124e9f745601978c050","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Compose and execute bounded workflow graphs

## Scenario

A team changes a named rule, runs a conditional command and can explain a refusal after restarting.

## Acceptance

- Composition is ordered and atomic. A committed event identifies one legal edge and consumes the correct budget.
- Actions cannot bypass guards or partially write.

## Notes

None.
