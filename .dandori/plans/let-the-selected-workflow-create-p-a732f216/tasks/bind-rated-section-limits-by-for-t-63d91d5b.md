---
format: 2
id: "t-63d91d5b754230e9650a08e7d506da61"
kind: "task"
status: "done"
summary: "Bind rated section limits by format"
parent: "s-4a22569fc4609a62477f5974486a4af0"
depends: []
design: ["p-a732f2166ec53a5d400c230b04f2ad39#context","p-a732f2166ec53a5d400c230b04f2ad39#decisions","p-a732f2166ec53a5d400c230b04f2ad39#modules","p-a732f2166ec53a5d400c230b04f2ad39#interactions","p-a732f2166ec53a5d400c230b04f2ad39#state","p-a732f2166ec53a5d400c230b04f2ad39#changes","p-a732f2166ec53a5d400c230b04f2ad39#locks","p-a732f2166ec53a5d400c230b04f2ad39#limits","p-a732f2166ec53a5d400c230b04f2ad39#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:07:48Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:15:02Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T15:34:19Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T15:47:53Z","reason":"Commit acc59a9. seam_release_limits_test.dart passes 36 of 36. CI run 51808607354 passes on Ubuntu and Windows. Its macOS job is still waiting for a runner."}
complexity: "complex"
seal: {"metadata":"585fb8cc47c5405c5e0f6830b71c2ef4d464640c36e947e38b35cc95cfb80ff2","structure":"6e2866256eefce653f535a47edd073b71871a8904dcc4d07514e7e08d4a17e78","Triage":"7d198cd3264549d0b7f91ea131e66a27e6d6d40c982b9c3a69d1098e65c22040","Design detail":"54d3cb7367ce4593dfbb3261d646ad599bd08240bd89a527cd8d6545da019d5b","Work":"97a962cf11590ab900720f78e637ae82086bf9ac4f0b5da24ebcd97edcf601d7","Acceptance":"bdc27e31ad3fb21e2c237fc7e2b99fcebb1ede21c6e760cc680c5f9c22416188","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind rated section limits by format

## Triage

components: yes | lib/src/codec.dart:1345 | Codec and triage share the limits.
state: yes | lib/src/core/workflow.dart:524 | Version overrides change validation.
concurrency: no | lib/src/core/checks.dart:543 | Registration is local to the runner.
boundary: yes | lib/src/workflow_loader.dart:2471 | Old custom settings can stop loading.
volume: no | lib/src/triage.dart:131 | Use the parsed count.
harm: yes | lib/src/integrity.dart:139 | Wrong limits reject stored work.

## Design detail

context: p-a732f2166ec53a5d400c230b04f2ad39#context
decisions: p-a732f2166ec53a5d400c230b04f2ad39#decisions
interactions: p-a732f2166ec53a5d400c230b04f2ad39#interactions
state: p-a732f2166ec53a5d400c230b04f2ad39#state
limits: p-a732f2166ec53a5d400c230b04f2ad39#limits
verification: p-a732f2166ec53a5d400c230b04f2ad39#verification

## Work

Move minWork and maxWork into default format fragments. Add internalFormatPolicy and FormatPolicy through the registry. Keep grammar-only calls unchanged. With registration add exactly `internalFormatPolicy: m.internalFormatPolicy,` after `internalWorkflowValidators: m.internalWorkflowValidators,` in test/support/seam_lock_counts.dart:93 and test/support/seam_proposal_counts.dart:42. No other locked changes here.

The inert signatures are in core/checks.dart. Carry the selected InternalWorkflowModule as CheckRegistry.formatPolicyOwner. Its internalFormatPolicy is FormatPolicy Function(ModuleWorkflowView, KindSpec, int version)?. Use the resolved kind and version. The tests inject through test/support/seam_release_binding.dart.

```dart
typedef FormatPolicy = ({Map<String, ({int? min, int? max})> limits, ChildProduction? production});
typedef ChildProduction = ({
  String targetKind, int targetFormat, String evidenceKey,
  bool Function(String from, String to) requiresEvidence,
  ({Diagnostic? error, List<Item> drafts}) Function(Item source, ActorPair actor, DocumentCodec codec) derive,
  Fields Function(ActorPair? sourceAuthor, String timestamp, List<({String id, String digest})> entries) seal,
});
```

## Acceptance

- Bounds alone follow selection, scoped versions and normal patches in loader and Dart paths, including missing versus null, global-version override and an unrelated owner. Document Design#changes 1-3 and 6 for bounds.
- Codec, create, replace, import where enabled and triage use the same bounds without changing grammar or snapshot rules. No core setting or patch exception remains.

## Notes

None.
