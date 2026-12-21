---
format: 1
id: "e-3eb40b0390ee73edbb7982aab97722e0"
kind: "epic"
status: "done"
summary: "Find work by name in a checkout while tools keep resolving the same IDs and evidence."
parent: "p-fe7e20e0669b9b57f964ee0507805ac3"
depends: []
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history","p-fe7e20e0669b9b57f964ee0507805ac3#index","p-fe7e20e0669b9b57f964ee0507805ac3#table"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:04:51Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-21T17:51:24Z","reason":"All four stories (s-1de29d40, s-11cf5a0b, s-6c95912b, s-91dae558) are done and CI run 50860816078 passed on ubuntu-latest, windows-latest, and macos-latest."}
seal: {"metadata":"f3bccd2437dc9443e875700d0db61a71a27c10057618fc73cb7ec5520ed588d4","structure":"8ed6b3fab2dba2377f90ca07f020b6769a3bcebe0dca753638873f76a547f19a","Outcome":"0b3b74243dbe4bb5473d4d1977a314ed2869222cd4c84778dfc739d30f851d55","Acceptance":"47d6e47ece950b8701196de4f6ca2191bff2d5193d157ef476f37b9a30d42b2d","Notes":"91fb6da10d1b0e0db7d7be239c8b533196963fc32330bf27f0350bdb064fe304"}
---
# Browse and move a store without changing its records

## Outcome

Browse readable records, a generated root index and a terminal table. Upgrade old checkouts through a guarded, resumable move.

## Acceptance

- Four independently reviewed stories cover placement, index and comparison scope, list output and migration.
- Preserve full IDs, sealed bytes, test grants and review evidence. Compare exact moves by blob and mode, not a rewritten history.
- Run the final migration with the new CLI after integrating parallel records. Check the index and a second empty preview.

## Notes

No default workflow names in lib/src. Use workflow data for kinds, directories, roles, steps and statuses. Read current design and criteria for review. Verify sealed history with check. Planner owns locked tests. Stop for review before changing any protected input. Estimate 14 tasks, 4 groups, 280 KB records, 65 KB code, 55 KB tests, 5 KB index and 40 KB rename metadata. About 445 KB or 120-145k tokens in full, about 85k for focused review.
