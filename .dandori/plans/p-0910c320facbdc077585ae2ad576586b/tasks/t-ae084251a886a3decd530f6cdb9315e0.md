---
format: 1
id: "t-ae084251a886a3decd530f6cdb9315e0"
kind: "task"
status: "done"
summary: "Either specified root line prevents generation. Otherwise initialize a local .lock exclusion."
parent: "s-7c5d3ad4badb0b0962be48d60a0453db"
depends: ["t-12e9772fa5fb79cd3f02090c585af87f"]
design: ["p-0910c320facbdc077585ae2ad576586b#handoff","p-0910c320facbdc077585ae2ad576586b#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:50Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T09:56:39Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T09:57:55Z","reason":"Limited .dandori/.gitignore creation to first store initialization and honored exact root .dandori/.lock exclusions; test/lock_ignore_test.dart passes (+5)."}
seal: {"metadata":"7675a4c93bb10332799db5be8df91b6ce1400bbd6ecd9dd705bb7e8c06019226","structure":"44dad3c2967e5ade64608a25ab9aada15aaaa12d63adc637d51c32a7b081e71f","Work":"10da7377712a032dac80217ae94a7db26972e66368f0d365adb3373664e16ff5","Acceptance":"2afd9fbe209c575b4ccab659e68ff4dbb66d1f051c96e6ac5c668ece6cf8d7f5","Notes":"955b9545c775e83cd34e20d5956fe54e0dd40e2f016182881e752b67c083ea59"}
---
# Limit lock ignore creation to initialization

## Work

Use exact root exclusion lines only at first store initialization. Preserve existing ignore files.

## Acceptance

- Either specified root line prevents generation. Otherwise initialize a local .lock exclusion.
- Neither create nor replace in an existing store creates or overwrites an ignore file.

## Notes

Astra owns the locked tests in `test/lock_ignore_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
