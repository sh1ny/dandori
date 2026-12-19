---
format: 1
id: "t-c8f95ff4d48b38a392049dd4151f995d"
kind: "task"
status: "done"
summary: "Create, encode, decode, show, filter and transition chapter data without review. Validate required immutable string, integer and boolean metadata, seals and reserved keys."
parent: "s-6e76383331b1d89d43e635bf9e4ad955"
depends: ["t-a40646f5eda8f0dee3fd7ff782587ab1"]
design: ["p-0910c320facbdc077585ae2ad576586b#schema","p-0910c320facbdc077585ae2ad576586b#loading","p-0910c320facbdc077585ae2ad576586b#graph"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:54Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:40:34Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:10:30Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T10:15:23Z","reason":"Implemented custom user metadata fields with sealing and --field KEY=JSON, plan.md root storage, shared gate/edge decision evaluation, and async readiness error surfacing in next; test/chapter_workflow_test.dart passes (+4)."}
seal: {"metadata":"81330ef43ff697d64b1bd4763a034de2a279cea3a1e05e2a9c8cb381d43c6655","structure":"5e14a533ebea3d1fac55890efe5d94a09191577f88e7d777b20f4b2ae33327f0","Work":"13412b1dbfc6b841510293248f4a9876c5b8656abf3ff0504d35b38fb5af766f","Acceptance":"d9a1a803f4f6291a68b2ed52b8753324076fc4499aa41285aaf6f639fd947de9","Notes":"b0f60fec990fdf579603d92dfae134e638980871fced20991a8f2f613364cb65"}
---
# Run chapter records with custom fields and no review

## Work

Bind the public configured runner, DocumentCodec and store to one definition. Advice 1.8: plan.md and --plan are stable storage and CLI vocabulary for all roots, not kind tests.

## Acceptance

- Create, encode, decode, show, filter and transition chapter data without review. Validate required immutable string, integer and boolean metadata, seals and reserved keys.
- Renamed child activation and completion drive next and authorization from roles. Unknown review is usage error 2.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.
- A failed activation check on a renamed child is an error in next, not evidence that the store has no ready work.

## Notes

Astra owns the locked tests in `test/chapter_workflow_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
