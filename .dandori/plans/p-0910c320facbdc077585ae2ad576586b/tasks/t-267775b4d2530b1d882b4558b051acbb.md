---
format: 1
id: "t-267775b4d2530b1d882b4558b051acbb"
kind: "task"
status: "done"
summary: "Send declared context only; no history, unrelated records, terminal input or environment. Validate external evidence and section subsets before one atomic write."
parent: "s-bea2d8523201d9c5ae618067161914f3"
depends: ["t-a41c5b96f6b405f8a250b10682e1d841"]
design: ["p-0910c320facbdc077585ae2ad576586b#plugins","p-0910c320facbdc077585ae2ad576586b#registry","p-0910c320facbdc077585ae2ad576586b#graph"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:12Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:38:19Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:45:32Z","reason":"Run external checks and trigger actions outside store lock with full snapshot and config drift checks; plugin_snapshot_test passes (+11)."}
seal: {"metadata":"f2f11ec0a0ccce4695bcb5ca882dea8d30f3ebf027d65376f1f30c5cf7dfc877","structure":"4cf8200233bc2c90ec0db5cd1477d3943a394e94bde8591ecefc436b05bf3c50","Work":"47db6721740fdf3d3b8cd45eccaa01aa91440a0fabc942657807af465fb9c640","Acceptance":"2ebdb4487810d5bca6166b7c2b999028fc5e94fc7a63cf826d409580df8a882a","Notes":"12575e9b21d156452dccd260d377f18e4d841fca69cdb511fccc64b99562f3f6"}
---
# Revalidate snapshots around external calls

## Work

Evaluate registered external predicates and actions on immutable input outside the project lock. Compare full membership, revisions and configuration after relocking, including after confirmation.

## Acceptance

- Send declared context only; no history, unrelated records, terminal input or environment. Validate external evidence and section subsets before one atomic write.
- Changed target, sibling, membership, configuration or diagnostics refuses without retry. Preview calls are marked. Historical replay runs no live handler.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.

## Notes

Astra owns the locked tests in `test/plugin_snapshot_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
