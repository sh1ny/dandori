---
format: 1
id: "s-31e2f3f8e747777bd8ec870cce73882d"
kind: "story"
status: "done"
summary: "Keep each pull request run and identify its checkout"
parent: "e-654068eb178b6ad957b778776c3a963a"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#ci"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:39Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:42:37Z","section":"Notes"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:11:39Z","section":"Notes"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T13:11:44Z","reason":"Opus passed story s-31e2f3f8 (53350dc) in round 1; PR https://github.com/sh1ny/dandori/pull/6 verified three overlapping non-cancelled runs (50491234216, 50491246947, 50491257843) with matching checkout and PR head summaries recorded in Notes."}
seal: {"metadata":"00f83f0df1ad574f054872bbe4f34b37db99e2da89a9fa3c68c6ec3d53faf6b2","structure":"b30e45f885a7a3a92a6c36e6aaf99b2ed7cef4809f242551d205efcff1467117","Scenario":"2acac4f523366c55977d929f693e18f3052b4945a09aa3769c823f8a91eba023","Acceptance":"44f51ecdb5ad5db2be80ec2ce0caa5b9326ba44d7e4c6ecccc24badd1e486354","Notes":"190d652a9508bd97dc659f7f772040970c9d98b2e13deaee001855925e93fc2e"}
---
# Keep each pull request run and identify its checkout

## Scenario

A coordinator pushes three updates before the first run finishes and can still identify each tested revision.

## Acceptance

- The assignee records the implementation PR, three head SHAs, run links, IDs and conclusions in Notes before closure and cites them in the finish reason (1.3).
- PR jobs report tested SHA, event head, run and attempt. Main pushes still supersede.

## Notes

Before closure the assignee records the PR, three overlapping heads, run IDs and attempts, URLs, conclusions and links to the executed tool/ci_identity.dart step in each run, matching checkout SHA and event head against each summary. Cite the evidence in the finish reason. The coordinator records main supersession separately after merge.

PR: https://github.com/sh1ny/dandori/pull/6 (three overlapping pull_request runs; none cancelled)
- Run 50491234216 attempt 1 (https://github.com/sh1ny/dandori/actions/runs/50491234216): conclusion success; pushed PR head bd258ade5c3cd9073911bffbc58a117614525f0f matched PR_HEAD_SHA and summary PR head; checkout and GITHUB_SHA merge commit 9f4a2ffcadd717d1c097faeb043548325910ed4b matched summary; step https://github.com/sh1ny/dandori/actions/runs/50491234216/job/155794117931#step:5:1
- Run 50491246947 attempt 1 (https://github.com/sh1ny/dandori/actions/runs/50491246947): conclusion success; pushed PR head fd4ab67fdb9d9850a00a534f8d0a62bd7c48479f matched PR_HEAD_SHA and summary PR head; checkout and GITHUB_SHA merge commit b5d16bd4cd10312c6915b3df16693b3af9d01a28 matched summary; step https://github.com/sh1ny/dandori/actions/runs/50491246947/job/155794155961#step:5:1
- Run 50491257843 attempt 1 (https://github.com/sh1ny/dandori/actions/runs/50491257843): conclusion success; pushed PR head 41b5cb86210c6b46c90af23d097c3c36bf04599c matched PR_HEAD_SHA and summary PR head; checkout and GITHUB_SHA merge commit 60e359d89862538914cdd732f072fc6b283da252 matched summary; step https://github.com/sh1ny/dandori/actions/runs/50491257843/job/155794189820#step:5:1
