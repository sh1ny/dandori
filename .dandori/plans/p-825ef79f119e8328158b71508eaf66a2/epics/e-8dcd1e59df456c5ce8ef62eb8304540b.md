---
format: 1
id: "e-8dcd1e59df456c5ce8ef62eb8304540b"
kind: "epic"
status: "done"
summary: "A person can ask for work in a new session, recognize decisions reserved to them, and install or remove the guidance without losing project data."
parent: "p-825ef79f119e8328158b71508eaf66a2"
depends: []
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification","p-825ef79f119e8328158b71508eaf66a2#integration","p-825ef79f119e8328158b71508eaf66a2#installation","p-825ef79f119e8328158b71508eaf66a2#publication","p-825ef79f119e8328158b71508eaf66a2#guides"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:08:25Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T15:21:08Z","reason":"All three stories (s-2739e0a6, s-31018628, s-efb56adf) passed code review and cross-platform CI; epic e-8dcd1e59 is complete."}
seal: {"metadata":"648fa3264b32e3306c26dcba1fb22bf0171e56bb2a85217f3a9295fe9c84c62a","structure":"ea2a0c4620437de60889c5daf0247128ddaccb3d05e1e5eca297e5ab61ad3e89","Outcome":"c9e3f40456bc902277b0ddacff59a6a2c142e78810323e0f32e4ad7789020745","Acceptance":"816fa9c530682531d2fe8cb4191dfffc7ea3276d641394560a575debff4d2181","Notes":"36dce191b68e6d4eda535556c68b00a9be687c26ccd12e50af91ed3fa05ecad1"}
---
# Orient a fresh agent without transferring authority

## Outcome

A person can ask for work in a new session, recognize decisions reserved to them, and install or remove the guidance without losing project data.

## Acceptance

- A single read covers all live work without widening next or bypassing approval.
- Setup preserves foreign content through upgrades, interrupted writes and removal.
- Ship the read, skill, integrations and people-first guides together after both parallel readers land.

## Notes

Use next and show. Lock each story before implementation. Stop on a wrong locked test and seek planner correction and owner approval. Complete each story through code review and matching CI before starting the next. Rebase and rerun projection fixtures per Design#integration. The release maintainer owns the manual guide walkthrough, not CI.
