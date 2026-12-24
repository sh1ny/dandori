---
format: 3
id: "s-0b5fb6ca5166df8b4489c8f3f50a1567"
kind: "story"
status: "open"
summary: "Bind the threshold to the selected format"
parent: "e-bb4fa06b48625f0f3b6fa734fe59ef9c"
depends: []
design: ["p-f7ca24966485a4e2ff8e4191f41e290e#context","p-f7ca24966485a4e2ff8e4191f41e290e#decisions","p-f7ca24966485a4e2ff8e4191f41e290e#modules","p-f7ca24966485a4e2ff8e4191f41e290e#interactions","p-f7ca24966485a4e2ff8e4191f41e290e#state","p-f7ca24966485a4e2ff8e4191f41e290e#recovery","p-f7ca24966485a4e2ff8e4191f41e290e#changes","p-f7ca24966485a4e2ff8e4191f41e290e#split","p-f7ca24966485a4e2ff8e4191f41e290e#limits","p-f7ca24966485a4e2ff8e4191f41e290e#recheck","p-f7ca24966485a4e2ff8e4191f41e290e#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T04:00:15Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T04:37:42Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"6be9c36381f195795f26a833e901f2694983eb2b","red":"seam_proposal_format_test: 10 pass, 39 fail; the selected format extension returned null instead of low.","files":[{"path":"test/seam_proposal_format_test.dart","mode":"100644","blob":"cae7f51d3b869d3049f8bcce009bd09f6bd2db97","bytes":16255,"sha256":"704fd2e46eb27abbe04d600190441c8108bee47b59b805c47665ab38e58c9b95","task":"t-9f50a5111d30c9ac4cd6108253611a25","introduced":true},{"path":"test/support/seam_proposal_boundary.dart","mode":"100644","blob":"e98fb8d72e285b6f62f796328ea0ee0db0053cbe","bytes":3970,"sha256":"f2ae03eae1871c7310bb930cd2f4470d88a4a11845e2343727c8a38a08ad635b","task":"t-9f50a5111d30c9ac4cd6108253611a25","introduced":true}],"manifestDigest":"f00b89eaf210f4580f5dc4cd82c3495ffc006cdca0f85f6e80106f72ab9844c6"}}
seal: {"metadata":"cdc770063e6ab7dd2074024cd239018ae3e0bf761afb1eec03846b288c973084","structure":"af19cd5592fd8db9a9e735429404468a598758292bce9a12a1b90c8dfb49ac01","Scenario":"5ee7b206e203be9a3fe62c99a1b44ea56f8d7c14c8f2848583506a1b6990a4ff","Acceptance":"abcc5ef1eac1aaa413559d8704cf6026092045c300ee2d7df7cc2e090b966bd6","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind the threshold to the selected format

## Scenario

A workflow author sets one version's threshold or uses an unrelated grammar without inheriting proposal rules.

## Acceptance

- Apply Design#modules and the threshold changes in Design#changes through all load paths and readers. Document the author fixes.
- Keep existing state and recovery working. Review and finish this story before the next code commit.

## Notes

None.
