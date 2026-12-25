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
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T02:46:36Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"dee47ed0e90c8e4201eabe614d97d51513a75eff","red":"test/seam_approval_recheck_test.dart: 22 pass, 6 fail. Four approvals mistake a candidate string for Git evidence, the unprompted operation never runs and the custom refusal publishes.","files":[{"path":"test/seam_approval_recheck_test.dart","mode":"100644","blob":"c21681a748880af5695fb793487beefc0e91b510","bytes":12029,"sha256":"4aad063045c0693547dea1ee6dc9114231a4d357b164fa2f13543c6ea3f31e6d","task":"t-f3117122469aa77f4e864c3f04e5b221","introduced":true},{"path":"test/seam_review_delivery_test.dart","mode":"100644","blob":"9df822a45807b12befe360ec285ab5f379c0f686","bytes":8822,"sha256":"f597426f72b72d6fa040b557792e4a955def3d3f4bdfe1181f10092862b04789","task":"t-f3117122469aa77f4e864c3f04e5b221","introduced":true},{"path":"test/seam_review_imports_test.dart","mode":"100644","blob":"dbb0c335f502873a7137abbc07c8dcf505a8ef4b","bytes":5899,"sha256":"9b713a0e18f022b4db66a9a183fcde320b64f02519f8205af980f501e4dd28d5","task":"t-f3117122469aa77f4e864c3f04e5b221","introduced":true}],"manifestDigest":"334ffa3c67e3c1b3c3bb62b496e4adfef5e00b47f7c23f30f89bcc500a675a4c"}}
seal: {"metadata":"54b852234a33cdba519a638b2b9cd627d8a131163cafe2bad2bcb1abdf1bc8ac","structure":"b8ba783f3671f1c9b021a0d9b5efa5a0e23a76d823a68f67bfc23a611f7489a9","Scenario":"e9a98d5716d23b423530e0714c281620d262db67cad234a7e7ccd0b7732e698a","Acceptance":"eb989aafd5f540fd5c9c8648d5632d1508d975cf83d4add75cbacdc46122d308","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
