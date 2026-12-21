---
format: 2
id: "t-7a910d582707fc4346cbd0b34d8a2710"
kind: "task"
status: "open"
summary: "Validate and fold plan verdicts in the shipped module"
parent: "s-8a0c87cbbe008c31bb98b6a8ade8c8f0"
depends: ["t-22f61cdbda41c16de0ace2e7db65ece8"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#review","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:28:15Z"}
complexity: "involved"
seal: {"metadata":"2b702c369d199c7899dcdc5580c3205d016526be7152957993c6feee431937fd","structure":"fb2c8eac7ff0a2e08bc6d46c718ff61d101b187ca6ac0045d31ed11b4e66c8a4","Triage":"346b0452e39d4ff7969fe38bc4399f149a211fedb7b351b5120e0812014f6e1d","Design detail":"49e932b680dd0536418e5e9ee12cbfe76fccfe0b679a583a74ea3b73a17037f6","Work":"ec22fc9630356c942b01712a66bda25233379ba18d607e5cefbbace63f8a564d","Acceptance":"fd549bc40079c679622d81ea037eb7d3ba1c64100bf00c22c72e77d964123d1f","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Validate and fold plan verdicts in the shipped module

## Triage

components: yes | lib/src/review.dart:1689 | The live check and offline replay must use the same report parser.
state: yes | lib/src/review.dart:1689 | A second verdict resolves blockers by their original IDs.
concurrency: no | lib/src/review.dart:1689 | Fold the submitted event list without a provider call.
boundary: yes | lib/src/review.dart:1689 | Citations and decisions cross the JSON report boundary.
volume: no | lib/src/review.dart:1689 | One pass over the review history is enough.
harm: yes | lib/src/review.dart:1689 | Dropping a blocker can permit a false pass.

## Design detail

context: The packet task supplies the citation scope and shared finding policy.
decisions: Place both report validation and the verdict fold under lib/src/modules/default/.
interactions: Bind distinct-author and verdict checks using the current source step and module-owned role.
state: Preserve the order of findings, resolutions and advice, including legacy unstructured events.
limits: Use the bound budget and never spend a round on a rejected report.
verification: Compare live and replay outcomes at each request, edit and pass.

## Work

Move verdictRole parsing and source-status uniqueness, report validation and both callers of the verdict fold into shipped registrations. Preserve change review as well as plan review.

## Acceptance

- Both report validation and the verdict fold live under lib/src/modules/default/ and are unreachable from core imports.
- Self-review, invalid citations and unresolved blockers refuse without a write. Valid legacy and renamed evidence replays with the original lock maps and positions.

## Notes

None.
