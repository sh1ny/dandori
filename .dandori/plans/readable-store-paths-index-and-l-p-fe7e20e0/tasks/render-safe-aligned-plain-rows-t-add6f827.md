---
format: 2
id: "t-add6f8275ebd2223d55f749e24b1effb"
kind: "task"
status: "done"
summary: "Filtered and empty tables include a header. Titles never create extra rows or escape sequences."
parent: "s-6c95912bbe153b84d7409fe3053c3367"
depends: ["t-760e0803b5a3b58ff2bff945a6a78080"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#table"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:02Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:55:20Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:55:22Z","reason":"Implemented aligned plain table rendering with visible control escaping in lib/src/discovery.dart; test/readable_table_test.dart and test/discovery_test.dart pass."}
complexity: "involved"
seal: {"metadata":"100ec879120eada09562b58c223a4a1d9e080a761c1c3c088804046e1b762659","structure":"248d04ef4a598230fee054ff5acf605487eecd9247b0bd8c90323c1cb7157e05","Triage":"7357700e3be8aa59013bb572fde7f6396ca0261e2dfae54e03124f40d13705e3","Design detail":"139b7a3894b0920ae12496939cfbf215f36350a39421313488df31c9b88693a4","Work":"5cce9d22b69d2783c3d7f126c146c0cc70a20d11aa830c5ec2e581706e2bad77","Acceptance":"f2f3044ab8309b841fe729ead6cd58f6ef7cb1fcaa516d698308941daf7ccdaa","Notes":"a36a255c5ad54d5792c2598399ab5f12711e89a309b61c604d6d992ebffc64e1"}
---
# Render safe aligned plain rows

## Triage

components: yes | lib/src/discovery.dart:286 | Coordinate lib/src/discovery.dart with the list command.
state: no | lib/src/discovery.dart:286 | Read selected rows only.
concurrency: no | lib/src/discovery.dart:286 | Use immutable inputs.
boundary: yes | lib/src/discovery.dart:286 | Filtered and empty tables include a header. Titles never create extra rows or escape sequences.
volume: yes | lib/src/discovery.dart:286 | Scan each selected row once.
harm: yes | lib/src/discovery.dart:286 | A title can inject terminal output or conceal another row.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Render full ID, kind, status and title after filtering. Size columns from selected rows and headers. Escape controls, preserve invalid diagnostics and pending release footer.
interactions: Filter once before either renderer.
state: No persistence or index dependency.
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Check column offsets and selected IDs, including empty, invalid and control input.

## Work

Render full ID, kind, status and title after filtering. Size columns from selected rows and headers. Escape controls, preserve invalid diagnostics and pending release footer.

## Acceptance

- Filtered and empty tables include a header. Titles never create extra rows or escape sequences.
- Check column offsets and selected IDs, including empty, invalid and control input.

## Notes

Baseline: test/readable_table_test.dart. Follow the module boundaries and workflow independence in the accepted design.
