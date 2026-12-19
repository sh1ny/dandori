---
format: 1
id: "s-bea2d8523201d9c5ae618067161914f3"
kind: "story"
status: "done"
summary: "Only explicitly mapped providers run and every call is bounded."
parent: "e-59115aad62a17deb1223a0c58bf3d72b"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:06Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:45:51Z","reason":"Completed Tasks 11-13 (plugin_grants, plugin_transport, plugin_snapshot); all Story 4 tests pass."}
seal: {"metadata":"30d4880879c713f9d61995dd255f589d3b330bbaf60180b1af26532007706ed5","structure":"a2a374fb9382484aa4eee2842a449aa6619508ed75a7fabb1da587e9a20a9d0a","Scenario":"acb82455e7bddaf75d69ac9b2fa1199287e670b1c5c2711740c61046e6fb4dd6","Acceptance":"19ab058bc3cbec910262c908d18b03b75e414021924082d366cac40bdbe6cd70","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Call trusted external checks and actions

## Scenario

A team uses an approved executable without giving project YAML permission to launch programs.

## Acceptance

- Only explicitly mapped providers run and every call is bounded.
- No lock spans external work and stale or invalid results cannot reach storage.

## Notes

None.
