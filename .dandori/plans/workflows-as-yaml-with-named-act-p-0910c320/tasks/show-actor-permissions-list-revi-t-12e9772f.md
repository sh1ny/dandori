---
format: 1
id: "t-12e9772fa5fb79cd3f02090c585af87f"
kind: "task"
status: "done"
summary: "Assignees can act through agents; owner and direct-person commands never offer the flag. Confirmation is distinct from owner-only completion."
parent: "s-7c5d3ad4badb0b0962be48d60a0453db"
depends: ["t-7dc5d78e5a166f17d112bb2a556164ec"]
design: ["p-0910c320facbdc077585ae2ad576586b#handoff"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:49Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T09:54:39Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T09:55:49Z","reason":"Implemented actor-aware guidance and help, list --json revisions, and concise plain next design references; test/handoff_views_test.dart passes (+4)."}
seal: {"metadata":"59d59a91a4a88f5ec997b0b2df3338a77515828bd892177fe91e67bd19033640","structure":"a73d9f879073e19f8f146560375fb1c219f9deaf7cf26219e76f5468b03224d1","Work":"2fa47ee2de2e67779daf4c1812c6839494175b0ca5d0d88feac6de6c75668ce0","Acceptance":"e1a5c7b4ab5dbf1c357ad9e8557d63884f9eec0a57d51e3b62b5b5464844aafb","Notes":"8a8a308d9af73f5c81df850f709c2de9e50e2f3f1008a3ec428e26de752c4a69"}
---
# Show actor permissions, list revisions and quieter next output

## Work

Derive guidance and help from each transition actor. Preserve a runnable direct command distinct from optional agent syntax in JSON.

## Acceptance

- Assignees can act through agents; owner and direct-person commands never offer the flag. Confirmation is distinct from owner-only completion.
- Filtered list revisions permit one conditional write and reject reuse. Keep diagnostics and order.
- Plain next keeps criteria, addresses once in inherited order and show instructions; JSON next and show retain bodies.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.

## Notes

Astra owns the locked tests in `test/handoff_views_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
