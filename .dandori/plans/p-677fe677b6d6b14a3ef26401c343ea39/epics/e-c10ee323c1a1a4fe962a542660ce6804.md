---
format: 1
id: "e-c10ee323c1a1a4fe962a542660ce6804"
kind: "epic"
status: "done"
summary: "Keep code review decisions stable from submission to offline replay"
parent: "p-677fe677b6d6b14a3ef26401c343ea39"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:57:25Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:16:02Z","reason":"All three stories (s-92820329, s-6e955a36, s-a3bacff9) passed code review and closed with green multi-OS CI evidence (runs 50621567807, 50624491375, and 50628789797) and verified compatibility on both ad90e01 and the current .dandori store."}
seal: {"metadata":"aaa98e771578cd80e21963312c5eb2ce24106a4f4109de586e3613f5646bfebe","structure":"b8d906cbf253abd6aa0fefa69c74810b3daead3cbd4fb14350035154010dc383","Outcome":"aa710b3e85e7b4dd1b561c97742e36bf64a442a76b4d5a9c25d084968eeb084e","Acceptance":"6576f5e768fcf4f1776051755fdf4451019690b9aee12a8967b7cbe74fb2aa2d","Notes":"0232b2da7f13205ad0fd2f7e8109bd4db542688ef37a0a13d6d507bd74977685"}
---
# Keep code review decisions stable from submission to offline replay

## Outcome

One policy selects committed evidence for each question. One verdict calculation governs the writer and reader. Existing valid verdicts remain usable offline.

## Acceptance

- Review, lock provenance, CI and finish use the intended evidence without changing eligibility or weakening checkout checks.
- Every existing valid verdict has identical replay results; malformed synthetic reports fail without partial changes.

## Notes

The compatibility gate covers the frozen ad90e01 corpus and this repository’s current .dandori store at cutover. Include any additional stores the owner identifies before release; do not assume there are none. Run the latter comparison separately from tests, read-only. Any changed valid result stops rollout, explained or not. Never reseal or change the accepted plan.
