---
format: 3
id: "s-29ebb1c9b39a6d88ee2e5c1eb5194733"
kind: "story"
status: "open"
summary: "Preserve the reviewed checkout and agent output without a Git rule in core."
assignee: "sh1ny"
parent: "e-4d6127bcc178a2f6bd17cd9cb1b33d51"
depends: []
design: ["p-18a16b46693eacdc26662604722a1a42#modules","p-18a16b46693eacdc26662604722a1a42#approval","p-18a16b46693eacdc26662604722a1a42#state","p-18a16b46693eacdc26662604722a1a42#interactions","p-18a16b46693eacdc26662604722a1a42#changes","p-18a16b46693eacdc26662604722a1a42#imports","p-18a16b46693eacdc26662604722a1a42#limits","p-18a16b46693eacdc26662604722a1a42#split","p-18a16b46693eacdc26662604722a1a42#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T01:57:26Z"}
seal: {"metadata":"0757fd66e3166e87914c0072c367694f6cced69c074dcda788ead00a09438fdd","structure":"b8ba783f3671f1c9b021a0d9b5efa5a0e23a76d823a68f67bfc23a611f7489a9","Scenario":"e9a98d5716d23b423530e0714c281620d262db67cad234a7e7ccd0b7732e698a","Acceptance":"eb989aafd5f540fd5c9c8648d5632d1508d975cf83d4add75cbacdc46122d308","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Recheck only the approval being confirmed

## Scenario

An owner waits before confirming a raised submission. Git HEAD can move. A different workflow uses candidate for a value unrelated to Git.

## Acceptance

- Deliver Design#changes only. Keep default commands, wire order, history, seals, digests and locks. No migration, resealing or protected edits. Check the four repairs and the manual review list in Design#imports.
- Before review recount the branch against Design#limits and compare frozen main against itself and the candidate as in Design#verification. Report SHAs, inventory digest, record and prefix counts and zero differences, including the full graph. Refresh on a changed base.
- Require integrated CLI check and Windows, macOS and Linux CI. Finish on the reviewed code. No part III dependency.

## Notes

None.
