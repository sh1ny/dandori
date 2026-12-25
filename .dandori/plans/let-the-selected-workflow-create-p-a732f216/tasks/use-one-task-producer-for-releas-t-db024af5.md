---
format: 2
id: "t-db024af50f626b414fbb42425471c15a"
kind: "task"
status: "done"
summary: "Use one task producer for release and repair"
parent: "s-5df65c2fa3ebf818a39be6f6879fab6b"
depends: ["t-049be3470362a7cf55d70ec84dc796dd"]
design: ["p-a732f2166ec53a5d400c230b04f2ad39#context","p-a732f2166ec53a5d400c230b04f2ad39#decisions","p-a732f2166ec53a5d400c230b04f2ad39#modules","p-a732f2166ec53a5d400c230b04f2ad39#interactions","p-a732f2166ec53a5d400c230b04f2ad39#state","p-a732f2166ec53a5d400c230b04f2ad39#changes","p-a732f2166ec53a5d400c230b04f2ad39#locks","p-a732f2166ec53a5d400c230b04f2ad39#limits","p-a732f2166ec53a5d400c230b04f2ad39#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:07:56Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:23:58Z","section":"Work"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T16:51:25Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T17:14:01Z","reason":"Commits 3910dec and 4a6d376. seam_release_production_test.dart passes 27 of 27, seam_release_limits_test.dart 36 of 36 and seam_release_target_test.dart 26 of 26. seam_release_publication_test.dart passes 4 of 16, as planned before the last task. CI run 51819314192 passes on Ubuntu and Windows. Its macOS job is still waiting for a runner."}
complexity: "complex"
seal: {"metadata":"ae7a61b1014e7be8421022311a1832c8f8c27171a568a6140ffb32bdd126eac4","structure":"f1b6e426a561aa935c130e10f833e8c26e3256d1cbc614af0de2e4e9142e3dd5","Triage":"ca25adbbb5fc1177c0740576510af8fc7ca52613dbbc26f7cbf946b53deab830","Design detail":"54d3cb7367ce4593dfbb3261d646ad599bd08240bd89a527cd8d6545da019d5b","Work":"0ae73c1c596c2a4262739058b8248bc6333b1c3fa6061652e3d4dcf5153953cc","Acceptance":"82d5204a3b8a6ebd848dc2d306e026cc7301bcf7a38d988477b2d9c84bed8637","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Use one task producer for release and repair

## Triage

components: yes | lib/src/release.dart:48 | Writer and repair share the producer.
state: yes | lib/src/release.dart:163 | Receipt bytes fix the recovery contract.
concurrency: yes | lib/src/guarded_commit.dart:630 | A later writer may repair a prefix.
boundary: yes | lib/src/codec.dart:1055 | Long scopes can fail child encoding.
volume: no | lib/src/release.dart:101 | Only the current batch is derived.
harm: yes | lib/src/release.dart:546 | Wrong content strands a missing child.

## Design detail

context: p-a732f2166ec53a5d400c230b04f2ad39#context
decisions: p-a732f2166ec53a5d400c230b04f2ad39#decisions
interactions: p-a732f2166ec53a5d400c230b04f2ad39#interactions
state: p-a732f2166ec53a5d400c230b04f2ad39#state
limits: p-a732f2166ec53a5d400c230b04f2ad39#limits
verification: p-a732f2166ec53a5d400c230b04f2ad39#verification

## Work

Extract shipped derive and seal and core child assembly. Keep direct engine counting until the final task. At use, name the missing setting or section in the field or structured error data, not only in the reason. Keep the resolved rated field when available. Keep one catch around derivation and encoding. Use the generation setting as the diagnostic field if no rated section is usable. Preserve both repair encoding failures and drift behavior.

## Acceptance

- For both release routes, preserve parent, task and receipt bytes, order, digests and names. Recover the main fixture after the parent or first child. A retained input or draft cannot alter stored data.
- Reject empty or dropped work, unusable mappings and oversize scopes with located diagnostics before publication. Keep the count check in the module, not a second mapping. Document the relevant Design#changes 5-6 cases.

## Notes

None.
