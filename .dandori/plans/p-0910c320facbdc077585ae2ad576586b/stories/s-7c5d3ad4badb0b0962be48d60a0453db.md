---
format: 1
id: "s-7c5d3ad4badb0b0962be48d60a0453db"
kind: "story"
status: "done"
summary: "Closing a child reports a waiting parent without closing it."
parent: "e-59115aad62a17deb1223a0c58bf3d72b"
depends: []
design: []
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:22:46Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T09:58:19Z","reason":"Completed Story 1 tasks t-7dc5d78e, t-12e9772f, and t-ae084251; parent_hint_test.dart, handoff_views_test.dart, and lock_ignore_test.dart all pass."}
seal: {"metadata":"0cf6ca4b14a4efe660dcbeccbc9bc430ce2e8f0ef15904f5989ade6b0abec40f","structure":"2f6d01baf130d5c2df29e7ebd5fdbf8aaa6b058c36ea0df7216c0c7b056b18a9","Scenario":"3fc09d947c4e637814549a1acefaba50b1b4e7e9682d2a80b6093030d2756e72","Acceptance":"ebd619e06826dd49495aed0a957e482ae1be01e84dc19c36160888176b3fd2ce","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Make the CLI handoff actionable

## Scenario

An agent closes the last task while work elsewhere remains ready. The responsible person needs the right command without another lookup.

## Acceptance

- Closing a child reports a waiting parent without closing it.
- Guidance respects actor roles, listing supplies revisions, next is concise and writes avoid redundant ignores.

## Notes

None.
