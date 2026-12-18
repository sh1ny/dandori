---
format: 1
id: "t-75671f1987dcd63a67dfded9ebcd828c"
kind: "task"
status: "done"
summary: "Preserve advice and present it before confirmation."
parent: "s-8c821caddd37111b3284654bb26e6c11"
depends: ["t-b2fcbb82a7fa561e260428c1c20d2507"]
design: ["p-df2e940137f2e6eb769d669433a77e72#workflow","p-df2e940137f2e6eb769d669433a77e72#findings","p-df2e940137f2e6eb769d669433a77e72#verdict","p-df2e940137f2e6eb769d669433a77e72#advice","p-df2e940137f2e6eb769d669433a77e72#checks"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-18T17:36:32Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:18:50Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T18:21:04Z","reason":"Implemented atomic Notes advice appending on request/pass and history-derived escaped advice presentation on accept preview, prompt, and JSON via reviewAdvice; test/review_advice_test.dart (4 tests) passes."}
seal: {"metadata":"3cad67aefd04e6d9b9945debccef90a0923af0295c916316ed07b4894d4fa7f4","structure":"bfdc3188c4210ea215a8cae658b1584fb729643fd5b9f99565b0fbd14834e1e9","Work":"f0215c92076aa9f25417acfca13df9861fd657df55a0fd5295382f697d58121f","Acceptance":"80c7b1c606815f99fcdbb1003d8f7a9594e4a25f4d1009964ee23b7c3f073dd7","Notes":"9a32863b22b1ab9c17669b76003574d6d63ead2202a0ca3d0d4608f88a970bf5"}
---
# Preserve advice and present it before confirmation

## Work

Have the default workflow append advice with the verdict and supply the acceptance preview and prompt from history. Keep the engine independent of finding fields.

## Acceptance

- A mixed request, reclassification and pass append each new advisory ID once without disturbing existing Notes. Replacing Notes cannot erase advice at acceptance.
- The owner sees ordered, escaped scenarios before confirming. Dry runs, failed writes and stale confirmation cannot commit a decision. A successful acceptance references the immediate pass and creates no child.

## Notes

Astra owns the locked tests in `test/review_advice_test.dart` and the shared fixtures in `test/support/review_round.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
