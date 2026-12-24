---
format: 2
id: "t-5d550cd44f78651c6937071490941f65"
kind: "task"
status: "done"
summary: "Move risk rules and keep explicit and pinned comparison inputs authoritative."
assignee: "sh1ny"
parent: "s-75a504d9c81137969d1fd9f18a5b8f12"
depends: ["t-09fcb770e8dd69601d0608fc84f9ea06"]
design: ["p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#hosts","p-2664e1516242c8c1aabd54672b412906#errors","p-2664e1516242c8c1aabd54672b412906#state","p-2664e1516242c8c1aabd54672b412906#changes","p-2664e1516242c8c1aabd54672b412906#permission","p-2664e1516242c8c1aabd54672b412906#split","p-2664e1516242c8c1aabd54672b412906#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:09:10Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T21:28:52Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-24T21:43:32Z","reason":"The default module owns raise rules, and comparisons read them there. The raises suite passes 61 of 61 locally, and CI run 51671326099 passes on Ubuntu and Windows at 15fa995."}
complexity: "complex"
seal: {"metadata":"8b6d532fcae5031676c561716aae801c7aa7a8c82af30fdfd6ae167006de1b52","structure":"692880a9109916d5646ecc88f321d510da491e979fb14876ab02655f667dab12","Triage":"2265fdd0f8914fbe3dd1e4fbae2394feba2a367967dca46a348bdf4a52690836","Design detail":"cde12f4c8f89df9f99e590da68a2067b8fcd6c23d8fb70a704d780e505dad0f2","Work":"dfbd1274af0b34a1f6e5490cc153dccbd2d0a5e255c6d4e49784bfe3e81969ac","Acceptance":"7e931776e3061376fae2de7e1f113391ac9b8f288e0a83c4448f51a4597a3b1c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Move raise rules and preserve comparison decisions

## Triage

components: yes | lib/src/workflow_loader.dart:2783 | Configuration feeds live and recorded comparisons.
state: yes | lib/src/code_review.dart:785 | Reopen with pinned rules and ranks.
concurrency: no | lib/src/comparison_scope.dart:481 | No new Git or lock operations.
boundary: yes | lib/src/core/workflow.dart:762 | Hosts supply plain rule maps.
volume: yes | lib/src/comparison_scope.dart:481 | Reuse rules across paths and lines.
harm: yes | lib/src/comparison_scope.dart:481 | A missed match lowers risk.

## Design detail

context: Use the shipped readers and generic list declaration from earlier tasks.
decisions: Remove core raise grammar and API. Keep recorded decoding separate.
interactions: Resolve references after existing validators. Change only the comparison default lookup.
state: Preserve explicit inputs, including empty rules, ahead of current settings.
limits: Design#permission permits one deletion only in the parameter removal commit.
verification: Compare all predicates, overrides, pins and ordered decisions. Run seam_lock_format.

## Work

Move raiseRules, remove its append name and document migration. Delete only the approved line. Before first code review run a generated main versus candidate comparison of workflows and patches outside the test tree, following the C.i method.

## Acceptance

- Enforce selected ownership, unrelated reuse and patch changes. Validate closed ordered rules, supplied Dart values, effective globals, levels and triggers with Design#errors ordering, codes and locations.
- Preserve all five predicates, counts, exclusions, equality, floors, signals, digests and Git order with current, explicit and pinned inputs. No tighter legacy decoding or weaker replay.
- Keep only Design#changes differences in integrated captures. Remove remaining displaced imports and core names within Design#split. No other locked edit or new public hook.

## Notes

None.
