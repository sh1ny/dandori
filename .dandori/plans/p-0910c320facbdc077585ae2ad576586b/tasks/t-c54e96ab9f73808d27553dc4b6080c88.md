---
format: 1
id: "t-c54e96ab9f73808d27553dc4b6080c88"
kind: "task"
status: "done"
summary: "First matching edge wins with short-circuit AND, single negation and fallback. Errors never select fallback. A no-match explains refusal."
parent: "s-8b42685f623e112f6d5104283b87b266"
depends: ["t-912f793bb0bdc0bb251d504eae0d6fcf"]
design: ["p-0910c320facbdc077585ae2ad576586b#graph","p-0910c320facbdc077585ae2ad576586b#registry"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:02Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:21Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:26:42Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:27:24Z","reason":"Verified conditional edge selection, short-circuit AND/negation, restoration cycle expansion, replay ambiguity check, and finite loop budgets; test/workflow_graph_test.dart passes (+13)."}
seal: {"metadata":"cbc52c05a644fff874b1ed64927079d43e0081129ad5df9cb8296206d65a43a0","structure":"0ba86c3565da9036312a71f8f8215e79187d7a1ab625605bc685cc8ba6cf2170","Work":"f276c69a3ec29a3925959aee91905ba27dd67321c84ea33e5c16d19ca29e065c","Acceptance":"3f1ffb8dff31200dc3a152c3001a441b9f192001be1bd0992d84cb516a71983e","Notes":"a3ed94eaf1313a487085c0fdfd5eab91b4380c2f970ccf8d97f0eb5f494e0a68"}
---
# Select conditional edges and enforce finite history budgets

## Work

Use one decision path for transitions and guidance. Count marked crossings by item and loop across replay, including restoration and default returns.

## Acceptance

- First matching edge wins with short-circuit AND, single negation and fallback. Errors never select fallback. A no-match explains refusal.
- Reject unmarked cycles, unused or nonpositive limits and ambiguous alternatives. Three shared returns survive reload; a fourth cannot fall through. Other exits remain legal.
- A lowered limit invalidates excess history. Edits and previews spend nothing. Default block and review returns are bounded at 100.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.
- Mark a blocked step with role: blocked. Use an ordinary edge into it and a return edge {id: resume, from: held, restoreBeforeBlock: true, loop: holds} instead of to. Expand every legal pre-block source before cycle detection. Reject the same restoration cycle with no loop marker, even if another cycle is bounded.
- Exhaustion returns errors[].rule = workflow.loop_limit with loop, count and limit. A failing readiness check makes next fail with exit 1, never a successful empty result.

## Notes

Astra owns the locked tests in `test/workflow_graph_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
