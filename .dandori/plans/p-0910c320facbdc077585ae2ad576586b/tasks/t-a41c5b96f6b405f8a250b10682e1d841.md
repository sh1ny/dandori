---
format: 1
id: "t-a41c5b96f6b405f8a250b10682e1d841"
kind: "task"
status: "done"
summary: "One JSON request and reply per fresh process; accept CRLF. Reject wrong handshake, invalid UTF-8, duplicate or extra data, oversized streams, bad exits and errors even when negated."
parent: "s-bea2d8523201d9c5ae618067161914f3"
depends: ["t-193cda139d82b460641871160f583079"]
design: ["p-0910c320facbdc077585ae2ad576586b#plugins","p-0910c320facbdc077585ae2ad576586b#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:10Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:28Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:36:51Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:37:26Z","reason":"Verified single-call JSON-line plugin transport, handshake, CRLF framing, 1 MiB/64 KiB stream bounds, 10s deadline reaping/pipe cleanup, sanitized diagnostics, and outside-checkout working directory; test/plugin_transport_test.dart passes (+15)."}
seal: {"metadata":"918bc303e2fa5920d535b51e4c39548dd11497d7dd424fd49c42633f076eb224","structure":"bd716744502b53fbf959f706a7857a971acb7f7aa9c19b84896967f5b4d60ddd","Work":"7c703445ddd172ae28d771a1edc6eaa0fa58b73718f88e94eafa4acc4aeac87d","Acceptance":"fa42fb148aa7fe95a654d4bec34795ff00e6e0c4434834bb61822888e68705c8","Notes":"68384eb68bd7284f1526da337a2036598ae2688b6718e1fe1e529ea14915e675"}
---
# Implement single-call framing, limits and process cleanup

## Work

Provide an injectable process boundary. Start directly outside the checkout with minimal environment, enforce the handshake before sending context and bound all streams and the full call.

## Acceptance

- One JSON request and reply per fresh process; accept CRLF. Reject wrong handshake, invalid UTF-8, duplicate or extra data, oversized streams, bad exits and errors even when negated.
- One 10-second deadline covers launch through closure. Explicit expiry at handshake or reply kills and reaps, closes handles and never retries. Escape diagnostics and omit payloads.
- Report failures with JSON errors[].provider, method and stage. The child working directory must resolve outside the project, even for an approved binary copied into the checkout.

## Notes

Astra owns the locked tests in `test/plugin_transport_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
