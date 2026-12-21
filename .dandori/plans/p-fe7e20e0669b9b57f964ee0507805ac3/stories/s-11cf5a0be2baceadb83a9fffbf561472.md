---
format: 3
id: "s-11cf5a0be2baceadb83a9fffbf561472"
kind: "story"
status: "open"
summary: "A maintainer wants an accurate root table after writes and merges without invalidating code reviews."
parent: "e-3eb40b0390ee73edbb7982aab97722e0"
depends: []
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#index","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:44Z"}
seal: {"metadata":"043e7f360857f6ea6e4651c1b2ee9a8a413a8a588eef6962177b61132f77fa8f","structure":"701d53caff1bf81f990ecb3e5c6182eb74ae7f00dbf0e8127436995338843a32","Scenario":"52a52f49d9a324aa45ee8500ac8e52617fed33bd3d6e7e9771762b5302d1a52b","Acceptance":"7207ca9145776feed5aa4db423dc824f2a4bae268d72a588787995db7d528584","Notes":"2e1f61cb4baef12b69c11fb021450d5f63a0d09214d994861d38d26dad3ba547"}
---
# Publish a workflow-driven index without changing review evidence

## Scenario

A maintainer wants an accurate root table after writes and merges without invalidating code reviews.

## Acceptance

- Exclude only generated output from comparisons and derive counts from the effective workflow.
- Detect stale output and refuse foreign files before writes, including release repair.

## Notes

Group 2 of four. Keep workflow policy in data. Finish with independent code review and checkout evidence.
