---
format: 2
id: "t-e15816892d085f8962a24254c714c1bd"
kind: "task"
status: "done"
summary: "Empty, filtered, invalid and pending lists retain the old wire shape and final newline alongside the new plain output."
parent: "s-6c95912bbe153b84d7409fe3053c3367"
depends: ["t-add6f8275ebd2223d55f749e24b1effb"]
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#table"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:05Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:55:28Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T15:55:30Z","reason":"Preserved exact list JSON wire protocol and documented table columns in command help; test/readable_wire_test.dart passes."}
complexity: "involved"
seal: {"metadata":"2f297b45bcb658e37d7de1d76c25e8456dd45ca812355c13d2c059443ae2a3da","structure":"ef20a69fe3b4f18a0abe6143f12f2a731e2c1f5a78f7ecb969dd52901f42a11e","Triage":"bde5ea6502a33b69adb9f4d912ec627e0284c92db1ecd5f6d3c08c1635843f43","Design detail":"d026b488ae638ea0778609ee1ee0efdfa508517cde7d073b4edf1f540ac84efe","Work":"4d7efe313a307096914243a69047458025f2544b9eceab45220d90d35224cebd","Acceptance":"eb9eb336d856d053bb6a579f220893b4ca7302c2cfb1fd149385661b7bd156f3","Notes":"6ab5da5ec41257f2be9b5380b2ade6a08188985d28c7b6b28762563cb02ea07c"}
---
# Keep the list wire contract and document selection

## Triage

components: yes | lib/src/engine.dart:650 | Coordinate lib/src/engine.dart with the list command.
state: no | lib/src/engine.dart:650 | Read selected rows only.
concurrency: no | lib/src/engine.dart:650 | Use immutable inputs.
boundary: yes | lib/src/engine.dart:650 | Empty, filtered, invalid and pending lists retain the old wire shape and final newline alongside the new plain output.
volume: yes | lib/src/engine.dart:650 | Scan each selected row once.
harm: yes | lib/src/engine.dart:650 | Scripts can lose rows or fail parsing after a display change.

## Design detail

context: p-fe7e20e0669b9b57f964ee0507805ac3#context
decisions: Preserve list JSON bytes, warnings, order, errors and exit codes. Keep index status out of listing. Explain default columns and JSON in command help and usage.
interactions: Filter once before either renderer.
state: No persistence or index dependency.
limits: p-fe7e20e0669b9b57f964ee0507805ac3#limits
verification: Pin deterministic CLI bytes with independent fixture fields.

## Work

Preserve list JSON bytes, warnings, order, errors and exit codes. Keep index status out of listing. Explain default columns and JSON in command help and usage.

## Acceptance

- Empty, filtered, invalid and pending lists retain the old wire shape and final newline alongside the new plain output.
- Pin deterministic CLI bytes with independent fixture fields.

## Notes

Baseline: test/readable_wire_test.dart. Follow the module boundaries and workflow independence in the accepted design.
