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
seal: {"metadata":"b5d736b6bb9016021ec5cd789179a1f81bd9be46604f60597d26f5e41f08e587","structure":"af19cd5592fd8db9a9e735429404468a598758292bce9a12a1b90c8dfb49ac01","Scenario":"5ee7b206e203be9a3fe62c99a1b44ea56f8d7c14c8f2848583506a1b6990a4ff","Acceptance":"abcc5ef1eac1aaa413559d8704cf6026092045c300ee2d7df7cc2e090b966bd6","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind the threshold to the selected format

## Scenario

A workflow author sets one version's threshold or uses an unrelated grammar without inheriting proposal rules.

## Acceptance

- Apply Design#modules and the threshold changes in Design#changes through all load paths and readers. Document the author fixes.
- Keep existing state and recovery working. Review and finish this story before the next code commit.

## Notes

None.
