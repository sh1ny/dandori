---
format: 1
id: "t-cec962e3b135425a95eba34f9f1d98bc"
kind: "task"
status: "done"
summary: "Require a fresh passing review and typed confirmation of the correct plan."
parent: "s-a87aa31cb3d04924adfed90a4627f3ca"
depends: ["t-296bf47c4fa1456d90a977d567afb8ac"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#states","p-65ad816e95fc4c97b4ab0269df528f39#evidence","p-65ad816e95fc4c97b4ab0269df528f39#digests","p-65ad816e95fc4c97b4ab0269df528f39#commands","p-65ad816e95fc4c97b4ab0269df528f39#store"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:50Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:40:52Z","reason":"Implemented in commits aeec963, c3ed780, and bbf227f and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"73b1d74c61009d78520130d22be4d136a74a9a704ee5c9b8039a8bd75eba20f3","structure":"98112d5f9a08e1feb7860d8847147d410d31e3823c2b25aa6e1d88317968b991","Work":"bdef6ef9787ae9a92afd3b591bd349060421f5b04dfede7c64fce8152c2e8663","Acceptance":"4dff3573fe5fd615ef16dcea0c208621bb7b470cfd8898d30402685f28746926","Notes":"87128a90d4be0f6e52c1a5cb5c48d1cd73e863eec8631e0ddf63ddbff081a452"}
---
# Record review and human acceptance

## Work

Implement request, pass, revise and accept. Inject the terminal, release the lock for input and check again after reacquiring it.

Have the generic engine resolve each review action through `TransitionSpec`. Use the named checks on the transition for reviewer identity, open questions, pass evidence and terminal confirmation. Keep terminal I/O behind the injected interface.

## Acceptance

- A request returns the plan to draft. Self-review and unresolved blockers prevent a pass. Revise removes current locks and requires a fresh pass.
- Only the owner can confirm a passed plan. A unique prefix or full ID succeeds. Reject wrong input, EOF, ambiguity, stale state, non-terminal stdin and agent calls.
- The pass records computed locks. Acceptance records the pass position and attestation, warns in both output modes and leaves only Notes editable.
- The accept transition names `terminalConfirm`, `locksMatchLatestPass` and `immediatelyAfterPass`. Live acceptance runs the confirmation outside the project lock and rechecks evidence after relocking. Replaying a recorded acceptance never prompts.

## Notes

Astra owns the locked tests in `test/review_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
