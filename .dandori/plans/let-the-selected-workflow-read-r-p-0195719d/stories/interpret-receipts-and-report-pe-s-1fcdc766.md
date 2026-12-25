---
format: 3
id: "s-1fcdc76646e16263716efa8eb5a3dceb"
kind: "story"
status: "open"
summary: "Interpret receipts and report pending children"
parent: "e-d720aeb5bbf25a0ed1799d174722398a"
depends: []
design: ["p-0195719d0746614dfc56c06e40bff7c4#context","p-0195719d0746614dfc56c06e40bff7c4#decisions","p-0195719d0746614dfc56c06e40bff7c4#modules","p-0195719d0746614dfc56c06e40bff7c4#interactions","p-0195719d0746614dfc56c06e40bff7c4#state","p-0195719d0746614dfc56c06e40bff7c4#output","p-0195719d0746614dfc56c06e40bff7c4#changes","p-0195719d0746614dfc56c06e40bff7c4#locks","p-0195719d0746614dfc56c06e40bff7c4#limits","p-0195719d0746614dfc56c06e40bff7c4#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T19:42:44Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T20:29:16Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"0e7d666c1dbc9a98e73a146a031fc844b6181c09","red":"mise run test -- test/seam_receipt_reads_test.dart: 11 failures including false claims for ordinary evidence. mise run test -- test/seam_receipt_output_test.dart: 8 failures including an inactive show slot refused as modules.reserved_slot.","files":[{"path":"test/seam_receipt_output_test.dart","mode":"100644","blob":"2a49520c422ae04ea36fc9734d0730446c5c3624","bytes":10779,"sha256":"174ceb79504c99c1ec8c9f88ed03bb514582ae3b73ddd08f47e3997bb1759af5","task":"t-f1b58eb0f22bcb172c63db7fb82919d7","introduced":true},{"path":"test/seam_receipt_reads_test.dart","mode":"100644","blob":"5a2049e21406149ed1dbe3f6cbcbfa081fca2e46","bytes":6695,"sha256":"81b7345938b60ede0e1b90406c59613ccb152aa66e0d89e344cd5656039201f6","task":"t-af6c6c0041db15d0ab2c1a4724088eb1","introduced":true},{"path":"test/support/seam_receipt_approval.dart","mode":"100644","blob":"47ddaa2c0c58676496a6cb32a9972d8d27e1c33a","bytes":5500,"sha256":"c2da75073956d6f4a0fdd05e27d1e4494c3b58b0f9b47938bd6f95fda0fb88c8","task":"t-af6c6c0041db15d0ab2c1a4724088eb1","introduced":true},{"path":"test/support/seam_receipts.dart","mode":"100644","blob":"bcdb3e6011f10ae123703cc26034e1cc6bfc278b","bytes":8093,"sha256":"ee777c9d39b283a82c7e46a5f626d589eecf34e21dd678d81655617bb36ab1f4","task":"t-af6c6c0041db15d0ab2c1a4724088eb1","introduced":true}],"manifestDigest":"552afb9fe97dc35cd8d963c7f97493364dbdbd256f68ac57b9ba1577107446ed"}}
seal: {"metadata":"e89a5e5117db6bff7b1d6c95f00f749de323033924387b817f5486575725323c","structure":"96d46d9a28a34e0b9f5dfb0a6976e433027dd68d290097ddeb6edf8d6596ceb8","Scenario":"e28b6089879c46a96680d26f97a8ddeeb2fc3e65e9c3cdb1dc5d8d222c60c042","Acceptance":"79db785d390054fc5280a7af2219d25906a868cdca7fcf935f6044972738730b","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Interpret receipts and report pending children

## Scenario

A workflow can use ordinary evidence without promising children. A producing format still protects the IDs and reports what is missing.

## Acceptance

- Both tasks pass with the existing writer. Check Design#changes 1-4 except for final guidance, internal moves and docs, plus the show change in entry 5. Keep seven live import pairs.
- Review and finish this story at its own commit before the recovery cutover starts.

## Notes

None.
