---
format: 3
id: "s-1ece002e375a2d8a31cf59b441582aae"
kind: "story"
status: "open"
summary: "Recover missing children without importing workflow policy"
parent: "e-d720aeb5bbf25a0ed1799d174722398a"
depends: []
design: ["p-0195719d0746614dfc56c06e40bff7c4#context","p-0195719d0746614dfc56c06e40bff7c4#decisions","p-0195719d0746614dfc56c06e40bff7c4#modules","p-0195719d0746614dfc56c06e40bff7c4#interactions","p-0195719d0746614dfc56c06e40bff7c4#state","p-0195719d0746614dfc56c06e40bff7c4#guard","p-0195719d0746614dfc56c06e40bff7c4#changes","p-0195719d0746614dfc56c06e40bff7c4#locks","p-0195719d0746614dfc56c06e40bff7c4#boundary","p-0195719d0746614dfc56c06e40bff7c4#limits","p-0195719d0746614dfc56c06e40bff7c4#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T19:42:46Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T20:29:20Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"0e7d666c1dbc9a98e73a146a031fc844b6181c09","red":"mise run test -- test/seam_receipt_recovery_test.dart: 2 failures. Ordinary evidence suppresses manual guidance and the count diagnostic ignores the selected key.","files":[{"path":"test/seam_receipt_recovery_test.dart","mode":"100644","blob":"7e3d921728023a000495cfd9d973ee99ffcfc5ff","bytes":3772,"sha256":"5fde979493860d22cbf2b79fb2ac9a5273707fba09fdf779e9d9a63b05198d68","task":"t-284fceca2d23bd952e99a57460bc043e","introduced":true}],"manifestDigest":"25691952e683b72d2a38f643ca0994298e08ce22204145095faea2d80e3a9d26"}}
seal: {"metadata":"24f7fdff1f067aa59560172dfcf292ccdf621b76ae665088d5cdd85c31077704","structure":"3c984607efc4ec5428a6ae98121c77e81994115ee919fdf31999e053a090c8ac","Scenario":"e5595b009e9ed32738bd1fd3b8068f067607b520d7333771841caed847f897b5","Acceptance":"2e6ff166171e34a68de179ded88686af70ff4a3ef09fa8f9a0720bea59e278b1","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Recover missing children without importing workflow policy

## Scenario

After the first story is reviewed and finished, an agent can reopen an interrupted store and complete just the missing writes. An ordinary evidence field cannot suppress manual creation advice.

## Acceptance

- Complete Design#changes, the approved edits and the exact boundary check. Recount against Design#limits. Review the remaining core knowledge and all older suites named in Design#verification.
- Run the final replay comparison and integrated CLI check in Design#verification. Report SHAs, inventory, counts and differences. Make the real cuts by hand across d6dfad4, d44360f and the candidate. Confirm all three CI platforms before merge.

## Notes

None.
