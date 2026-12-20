---
format: 2
id: "t-7735ac4e164f97649efd7e074df38fe3"
kind: "task"
status: "done"
summary: "Require complete tree inventories and exact blobs"
parent: "s-99c1de18f3c03fd9d0d9b1849ef8ce81"
depends: []
design: ["p-f17d7457460d555e899a04050b194a38#context","p-f17d7457460d555e899a04050b194a38#decisions","p-f17d7457460d555e899a04050b194a38#interactions","p-f17d7457460d555e899a04050b194a38#state","p-f17d7457460d555e899a04050b194a38#limits","p-f17d7457460d555e899a04050b194a38#verification","p-f17d7457460d555e899a04050b194a38#modules","p-f17d7457460d555e899a04050b194a38#reader"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T23:33:47Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:44:09Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T00:51:03Z","reason":"Landed in 7fb3a66; 3-OS CI run 50561046548 (https://github.com/sh1ny/dandori/actions/runs/50561046548) green and test/git_inventory_test.dart passed locally."}
complexity: "complex"
seal: {"metadata":"ab2ffae33168d445076cbfd958390a88b7eec474ff3f9b745da4d844dae0df5a","structure":"3e7e67c3f9df41a684f5c5c5d9f2a6c36a6a40f0b3ebe9acb9d3f17549f3f114","Triage":"5000c4ffafbe9f51c4b19ee8ba31ad07c70658e8d4d51f2f61ea927660371701","Design detail":"69c0e25383cfd8600d3f7c14f9a26dd6660d9d04f9d17508ee3b5e4b29632666","Work":"554f0ebbb4c69fb262a41bf385f56fffcc3ac055e7b490983a9229f3eee2cf49","Acceptance":"a3fe2a11ce1d70f6fd26756967686ecd1b1f8885f9ea4567a792c9ec7648841d","Notes":"456db564ad8b3e1d6ff5a6bfe44dcf8a040c9237f932975dad49693747d31af5"}
---
# Require complete tree inventories and exact blobs

## Triage

components: yes | lib/src/git_comparison.dart:192 | Review and lock consume complete trees.
state: yes | lib/src/git_comparison.dart:192 | Only complete evidence may populate caches.
concurrency: yes | lib/src/git_comparison.dart:192 | Drain both streams before returning.
boundary: yes | lib/src/git_comparison.dart:192 | Git produces byte records.
volume: yes | lib/src/git_comparison.dart:192 | Bound diagnostic snippets and avoid repeated reads.
harm: yes | lib/src/git_comparison.dart:192 | Partial trees can hide edits.

## Design detail

context: p-f17d7457460d555e899a04050b194a38#context
decisions: p-f17d7457460d555e899a04050b194a38#decisions
interactions: p-f17d7457460d555e899a04050b194a38#interactions
state: p-f17d7457460d555e899a04050b194a38#state
limits: p-f17d7457460d555e899a04050b194a38#limits
verification: p-f17d7457460d555e899a04050b194a38#verification

## Work

Adapt Specwright byte framing, strict names and failure checks behind ComparisonSource. Validate ls-tree headers and complete inventories, object kinds, sizes and blob lengths before returning or caching. Preserve existing digest, packet, grant, acceptance and direct and PR finish invariants.

## Acceptance

- Reject stderr, stream errors, duplicates, bad modes and names, truncated records and short blobs. Preserve tabs, spaces, Unicode, binary bytes, links and gitlinks.
- Exercise current review and planning Git callers and compare their existing outputs. No raw blob or environment leakage, no working diff or Git under lock. Attribute every adapted region.

## Notes

Astra baseline: test/git_inventory_test.dart. Activate reviewed planner input only after green bootstrap CI, in this story’s lock commit. Follow the epic publication gates. Escalate wrong tests to Astra and owner; do not change locked tests.
