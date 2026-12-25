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
seal: {"metadata":"9e1bbc2fbb748cf79ebca0afaaf32fda52736e917ef3faeb7cf21d3df2fffab0","structure":"3c984607efc4ec5428a6ae98121c77e81994115ee919fdf31999e053a090c8ac","Scenario":"e5595b009e9ed32738bd1fd3b8068f067607b520d7333771841caed847f897b5","Acceptance":"2e6ff166171e34a68de179ded88686af70ff4a3ef09fa8f9a0720bea59e278b1","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Recover missing children without importing workflow policy

## Scenario

After the first story is reviewed and finished, an agent can reopen an interrupted store and complete just the missing writes. An ordinary evidence field cannot suppress manual creation advice.

## Acceptance

- Complete Design#changes, the approved edits and the exact boundary check. Recount against Design#limits. Review the remaining core knowledge and all older suites named in Design#verification.
- Run the final replay comparison and integrated CLI check in Design#verification. Report SHAs, inventory, counts and differences. Make the real cuts by hand across d6dfad4, d44360f and the candidate. Confirm all three CI platforms before merge.

## Notes

None.
