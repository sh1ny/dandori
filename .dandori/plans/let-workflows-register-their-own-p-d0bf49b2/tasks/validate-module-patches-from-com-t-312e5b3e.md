---
format: 2
id: "t-312e5b3e2a27e015c47c9b64997b5154"
kind: "task"
status: "done"
summary: "Validate module patches from compiled scope declarations"
parent: "s-849e27852ef5ab24478c2f2c06f82a86"
depends: ["t-1b03773a5da8650bc31219e07bd3f261"]
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#integration","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-22T01:38:17Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T02:52:06Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-22T02:52:26Z","reason":"Shared buildModuleFragmentIndex with workflow_patches.dart to validate patch set operations across all six definition scopes (workflow, kind, format, section, step, transition), allowing declared patchable leaves including omitted optional scalars while preserving ID selectors, scalar types, atomicity, later-set precedence and legacy cycle leaves until t-7bb777bc. Verified in test/seam_scoped_schema_test.dart (+49) and test/seam_review_fixes_test.dart (+21). CI green on Windows, Ubuntu and macOS at 8edf9270a91ed4ff548fbeb2d411128bb10902cb: https://github.com/sh1ny/dandori/actions/runs/50956544489"}
complexity: "involved"
seal: {"metadata":"09892b580504660a9d7a36ff110ab83bcedc381ea3acc629e5c53d98854f8de3","structure":"dfd3096300069fcb2dfb66f68feb7e7da23e2625386caa3267bde3a59c1845a0","Triage":"62b69fdcac1e9bb6e7ff2403a5a4b6f24a03d177965d079abb48b7894e0bca17","Design detail":"e0faf4c10f41d97b42f8f6726b6e68c6c714b05eea737ab4b32e9fc99f3f4e38","Work":"fca26b82b3ba68147138ff3878327ae514f874f6b7b7a9966c5dff6a1ac2fcfd","Acceptance":"80219af08537cef7ebee22919f90ca3d538a11975c44ca1c23fa15d1260e297b","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Validate module patches from compiled scope declarations

## Triage

components: yes | lib/src/workflow_patches.dart:52 | Patch traversal must share schema metadata with the compiler.
state: yes | lib/src/workflow_patches.dart:52 | Later layers see earlier changes without mutating the base.
concurrency: no | lib/src/workflow_patches.dart:52 | Compose before any provider or writer runs.
boundary: yes | lib/src/workflow_patches.dart:52 | A valid ID selector must not grant access to undeclared leaves.
volume: no | lib/src/workflow_patches.dart:52 | Resolve the containing definition as the existing path traversal runs.
harm: yes | lib/src/workflow_patches.dart:52 | Changing a protected leaf could silently alter policy.

## Design detail

context: The current optional leaf table names fields of one shipped workflow.
decisions: Consult the fragment on the selected object, not just its last path segment.
interactions: Share declarations between composition, setup and compilation.
state: Keep the selected modules fixed throughout all layers.
limits: Retain the existing selector and scalar restrictions.
verification: Exercise valid, missing, mistyped and protected leaves in each scope.

## Work

Teach set operations to enforce fragment ownership and patchability, including optional leaves. Keep the existing cycle behavior until its declarations move in the cycle task.

## Acceptance

- Use the very same fragment declarations as t-1b03773a5da8650bc31219e07bd3f261 for patch validation at workflow, kind, format, section, step and transition scope. No separate per-scope field lists.
- Allow a declared patchable leaf on an existing selected object, including an omitted optional scalar. Preserve ID selectors, scalar types, atomicity and later-set precedence. Reject wrong scopes, unknown keys, nonpatchable leaves, missing parents and invalid types with layer and path.
- Run the accepted and refused patch cases in test/seam_scoped_schema_test.dart. Recompile to the expected typed value without changing sibling definitions or the base document.
- Finish before t-7bb777bc starts. That task moves the four legacy cycle leaves to the owning fragments and removes their special cases from the patcher.

## Notes

None.
