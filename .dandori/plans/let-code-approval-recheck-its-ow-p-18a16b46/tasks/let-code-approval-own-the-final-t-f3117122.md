---
format: 2
id: "t-f3117122469aa77f4e864c3f04e5b221"
kind: "task"
status: "done"
summary: "Bind the recheck to the current subject, correct four repairs and enforce exact imports."
assignee: "sh1ny"
parent: "s-29ebb1c9b39a6d88ee2e5c1eb5194733"
depends: []
design: ["p-18a16b46693eacdc26662604722a1a42#context","p-18a16b46693eacdc26662604722a1a42#decisions","p-18a16b46693eacdc26662604722a1a42#modules","p-18a16b46693eacdc26662604722a1a42#approval","p-18a16b46693eacdc26662604722a1a42#interactions","p-18a16b46693eacdc26662604722a1a42#state","p-18a16b46693eacdc26662604722a1a42#limits","p-18a16b46693eacdc26662604722a1a42#changes","p-18a16b46693eacdc26662604722a1a42#imports","p-18a16b46693eacdc26662604722a1a42#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T01:57:28Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T02:59:55Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Claude Opus 5.6","channel":"cli","at":"2026-12-25T03:06:08Z","reason":"Code acceptance supplies the recheck of its own commit, and the engine no longer reads a candidate key. The locked suites pass 28, 5 and 5 locally, and CI run 51713671171 passes on Ubuntu and Windows at a3f9a8c."}
complexity: "complex"
seal: {"metadata":"cbb38248a1e7b8a338173df1d1681bafdbb077f47a9dd9d23868b835eeae63fb","structure":"c3646ef779c5ec099bce1ed96d6d535ab5e0832d6014e08e541a1d398d22df75","Triage":"db835e28f84003877c5a9200bec89eb2edb1154475049922fefa7bcf6752d7cf","Design detail":"5510c01d5c434d5684fdba16d9e31c08c7c3c4a32fa1df8787bec156ad3ddb8a","Work":"7a4d6ea6e25fee345b05a625580776ef5ba4413f3ae36acd24d6667569000ed4","Acceptance":"b8741c6ead32113a735ed704f682c6d686655190297efc4480006b33c38417d6","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Let code approval own the final HEAD read

## Triage

components: yes | lib/src/core/checks.dart:159 | Both preparers and the writer share one result type.
state: yes | lib/src/code_review.dart:3688 | Replay needs the original submission facts.
concurrency: yes | lib/src/engine.dart:3726 | HEAD can move during confirmation.
boundary: yes | lib/src/code_review.dart:1520 | Agents read ordered packet keys.
volume: yes | test/seam_import_test.dart:90 | A transitive path can reach policy from every runner.
harm: yes | lib/src/comparison_scope.dart:1005 | A stale approval could cover another commit.

## Design detail

context: Line numbers refer to 9961cea. Keep shipped policy in place.
decisions: Follow Design#approval. Add only the internal nullable operation, not a public phase.
interactions: A non-null subject replaces the operation even with null. A null subject contributes neither.
state: Capture the verified candidate, ID and comparison only. Never persist the operation or read Git offline.
limits: Keep preparation and the final read outside the lock. No retry or extra reads.
verification: Only seam_approval_recheck_test.dart belongs in red evidence. Captures, patch case and exact guard pass before and after.

## Work

Update ApprovalPrepareResult, both producers and the guarded writer together. Share verifyExactCheckout. Then correct the four repairs, check the Dart fallback warning in docs/workflow-reference.md and complete it only if missing. Check the exact import guard last.

## Acceptance

- Implement every timing, skip, replacement and failure case in Design#approval. Use the literal field: 'candidate' for the second read, not the commit variable. Preserve both repairs, rule IDs, location, exit, fresh checks and refusal bytes. An unrelated candidate causes no Git call.
- Keep Design#changes as the only differences, including the internal record shape. Use item in the four repairs. Preserve packet keys, guidance, CI proofs and replay. Keep the missing projections and patched fallback refusal in Design#verification green.
- Meet Design#imports exactly, including added and stale edge failures. No core policy, public API change or locked edit.

## Notes

None.
