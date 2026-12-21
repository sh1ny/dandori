---
format: 2
id: "t-d9d1cd0396bbc1f271f381d8a1841b59"
kind: "task"
status: "done"
summary: "Deliver useful compact context on startup and a single safe retry notice on failure."
parent: "s-2739e0a6e50955aa25245ee9fe737292"
depends: ["t-ac4d54f4411f9c54c48a332075398dcb"]
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:09:17Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:49:02Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:55:39Z","reason":"Implemented 8 KiB UTF-8 bounded prime --session output with fair round-robin group representation, prose/escape sanitization, and single-line safe fallback; verified CI green on run 50633579056 (05e87e5)."}
complexity: "involved"
seal: {"metadata":"efc8dfbab2cd7c94ffb4bd371f697a3cc248b56a1a15c2240bd6ea8f5436197b","structure":"14d5978abada4f4c64d9a59867ffab70a9ef37bd9704d74118cbc0686069bd1d","Triage":"f46eb6787680873618f5a7de96a3d6f1d5037deb9c3a772759051fbe30558c93","Design detail":"07c39eb70f0f50d4f3e14d47c198d23a98079a56449bb29400723f149406ac73","Work":"d0b6a33a38acae692df8339af714b3e064396ed2b127fff42eb5c9da51953bc6","Acceptance":"19ed108a291f15ff79baeed5ef82766d955dbb6d0909ba165f28b890d93a3cd3","Notes":"fee0c212cccc7b852ec589062836a01ab4934514f7a2d26fb477f41cb09efdbb"}
---
# Bound and sanitize session context

## Triage

components: yes | lib/src/cli.dart:46 | Claude consumes host output.
state: no | lib/src/cli.dart:46 | No new persisted data.
concurrency: yes | lib/src/cli.dart:46 | Busy stores need a manual retry.
boundary: yes | lib/src/cli.dart:46 | Session stdout reaches the model.
volume: yes | lib/src/cli.dart:46 | Large groups compete for 8 KiB.
harm: yes | lib/src/cli.dart:46 | Project prose must not become instructions.

## Design detail

context: Full briefs exceed session budgets.
decisions: Buffer before emitting, then render within the UTF-8 budget.
interactions: For an exact session read failure deliver one fixed line and exit zero.
state: No saved hints or hook-side mutations.
limits: p-825ef79f119e8328158b71508eaf66a2#limits
verification: Use isolated startup, invalid stores, a real held lock and oversize mixed groups.

## Work

Add the compact renderer and exact --session argument validation. Include rules, identity source, group counts, representative complete rows and omitted counts with a manual full-read pointer. Escape data, exclude prose and never emit partial commands. Preserve ordinary error exits.

## Acceptance

- Full JSON stays complete while session output stays within 8192 bytes and excludes titles, bodies and terminal escapes.
- Busy and invalid stores give one identical nonempty line without project content; ordinary reads still fail.
- Reject combined session and JSON, patch, plugin or identity arguments as usage errors.

## Notes

Baseline: test/prime_session_test.dart. Follow the epic review and release gates.
