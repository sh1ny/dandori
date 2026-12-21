---
format: 1
id: "t-b2fcbb82a7fa561e260428c1c20d2507"
kind: "task"
status: "done"
summary: "Validate and lock the default Risk section."
parent: "s-8c821caddd37111b3284654bb26e6c11"
depends: ["t-d9ca91fb18f59f50a42a538590419f06"]
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#risk","p-df2e940137f2e6eb769d669433a77e72#diff","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:31Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:17:10Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:17:42Z","reason":"Enabled SectionShape.labeledFields validation for Risk (Users, Threats, Scale, Good enough) in defaultWorkflow format 2 plan; test/review_risk_test.dart (2 tests) passes."}
seal: {"metadata":"a0ef09603ae519af64765cb0c8e4dd6f29d9e398d1fd7d48e46f46b68704a25e","structure":"39337c7198151871512a9790500c66c07db19cfee4eb4531e507386e71ca2051","Work":"5f770cbd0a413c52588922e7aa09b8c342d73dd8212a68cb018d7e48ba059154","Acceptance":"82d8bc90627283c0a1ae9113e460c664665f1e3ede7f34cd68348b359d418051","Notes":"a94b61af44a3c0b89093781c98e0053bc122a5bd43f8ceaebdc3fb994b835405"}
---
# Validate and lock the default Risk section

## Work

Define Risk in the default format 2 plan kind. Check its labels and order on input and read. Reuse section edits, import, comparison and locks.

## Acceptance

- Reject missing, blank, duplicate, reordered and unexpected Risk fields. Existing format 1 documents need no Risk.
- Imported and replaced Risk changes reach review. A locked Risk change fails even with a new seal.

## Notes

Astra owns the locked tests in `test/review_risk_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
