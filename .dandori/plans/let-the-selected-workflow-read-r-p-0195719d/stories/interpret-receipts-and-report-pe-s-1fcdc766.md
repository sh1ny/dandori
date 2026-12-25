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
seal: {"metadata":"de0894dd58ac40602f199d7a2b91f1aa06f8093cb7ff6a39bc6767f2b99ec689","structure":"96d46d9a28a34e0b9f5dfb0a6976e433027dd68d290097ddeb6edf8d6596ceb8","Scenario":"e28b6089879c46a96680d26f97a8ddeeb2fc3e65e9c3cdb1dc5d8d222c60c042","Acceptance":"79db785d390054fc5280a7af2219d25906a868cdca7fcf935f6044972738730b","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Interpret receipts and report pending children

## Scenario

A workflow can use ordinary evidence without promising children. A producing format still protects the IDs and reports what is missing.

## Acceptance

- Both tasks pass with the existing writer. Check Design#changes 1-4 except for final guidance, internal moves and docs, plus the show change in entry 5. Keep seven live import pairs.
- Review and finish this story at its own commit before the recovery cutover starts.

## Notes

None.
