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
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:19:08Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"85466a60e64623706add3ea66ea3875a7db86ab7","red":"Each mise run test -- <file> exited 1 on Windows. test/readable_scope_test.dart: 2 failed (index leaks into both review packets; three negative controls pass); test/readable_index_test.dart: 3 failed (no index on custom creates and reindex unavailable); test/readable_refresh_test.dart: 4 failed (missing warning and refresh; user index did not block write or repair)","files":[{"path":"test/readable_index_test.dart","mode":"100644","blob":"4857695579491df5997d4b57d4f5cca7c0fe8301","bytes":5273,"sha256":"d00ac318be95aeb1e36bf4d1f82c2f7dd45a8d4d13fac81c1d08f23d7b4ec0f0","task":"t-780972bdce63eb005fe35fb3550a4cb4","introduced":true},{"path":"test/readable_refresh_test.dart","mode":"100644","blob":"a2965ec991fef5d8595f5062dc643d6ed846f4a2","bytes":3621,"sha256":"46b99d8cd63f766e81fd723c24d78a7c781c3d59ac51d9ea1179c402f60948cb","task":"t-760e0803b5a3b58ff2bff945a6a78080","introduced":true},{"path":"test/readable_scope_test.dart","mode":"100644","blob":"44176164cdb934f769cea8c065798d35f8fb0837","bytes":1907,"sha256":"81ab09d9ec251f7096e45ff9828956b719de26c747fc304e78939100fc0fec57","task":"t-e821a658b74d52998e30b0a51819385a","introduced":true},{"path":"test/support/readable_store.dart","mode":"100644","blob":"4174cc4e00ae0dced1d0750c35b17159a48a0765","bytes":4143,"sha256":"e836676de99adc741dfc2c15bbaf1aa26fa3ea62a2b070c87179f2602c1f431d","task":"t-780972bdce63eb005fe35fb3550a4cb4","introduced":true}],"manifestDigest":"402c316cee37fd50074e1caf3852a82b16fc69c399c94430c9019f629c184c52"}}
seal: {"metadata":"331e14e02714650920af18791e37191c6f1b6a1f325ed0f30db64304ec339b51","structure":"701d53caff1bf81f990ecb3e5c6182eb74ae7f00dbf0e8127436995338843a32","Scenario":"52a52f49d9a324aa45ee8500ac8e52617fed33bd3d6e7e9771762b5302d1a52b","Acceptance":"7207ca9145776feed5aa4db423dc824f2a4bae268d72a588787995db7d528584","Notes":"2e1f61cb4baef12b69c11fb021450d5f63a0d09214d994861d38d26dad3ba547"}
---
# Publish a workflow-driven index without changing review evidence

## Scenario

A maintainer wants an accurate root table after writes and merges without invalidating code reviews.

## Acceptance

- Exclude only generated output from comparisons and derive counts from the effective workflow.
- Detect stale output and refuse foreign files before writes, including release repair.

## Notes

Group 2 of four. Keep workflow policy in data. Finish with independent code review and checkout evidence.
