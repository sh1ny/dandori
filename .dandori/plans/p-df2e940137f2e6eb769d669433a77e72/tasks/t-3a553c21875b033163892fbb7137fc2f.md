---
format: 1
id: "t-3a553c21875b033163892fbb7137fc2f"
kind: "task"
status: "done"
summary: "Compare addressed lines with the last completed round."
parent: "s-c8e68d859c718f86c5859e215cecd71e"
depends: ["t-07e2c80a0647d52ebc1227a7ae46cdce"]
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#rounds","p-df2e940137f2e6eb769d669433a77e72#diff","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:28Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:10:35Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:11:37Z","reason":"Implemented LCS line diff across comparison units and later-round diff packets with earlier findings; test/review_diff_test.dart passes."}
seal: {"metadata":"137f159570bf1faa451daf4d6d7ac654406d5768974e04b7367d66c04ed05cd5","structure":"ee56ee13691fd2d9fb88d720acb4b6f50a80fbff465338400896f2838ecc1826","Work":"6812e2c2396483996abdc8259b4eca28d53cd3be64a40b7008af7f6fb366ca77","Acceptance":"030c0f6703b0a04951da7f6356adb8672a2f55ef223baec37161677ba872b0bc","Notes":"ab2aa140062a40e764651d765e1e1819aef9dd7cfa8856362dbffe902b4c08ff"}
---
# Compare addressed lines with the last completed round

## Work

Let the default workflow select comparison units. Compare normalized lines independently of Markdown and return only unmatched lines plus earlier findings.

## Acceptance

- Repeated lines follow the deletion tie rule. Replacements, deletions, added and removed blocks, moves, summary edits and CRLF have stable addresses.
- Revise, withdraw and a reviewer change preserve the baseline. Plain text and JSON omit unchanged prose and Notes. Notes alone produce no diff.

## Notes

Astra owns the locked tests in `test/review_diff_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
