---
format: 3
id: "t-63a9ed3051f52b1e88e6024d8b54b2d3"
kind: "task"
status: "done"
summary: "Keep the project lock file across install and uninstall. Prove a publisher using a previously opened handle excludes a new setup process until release."
assignee: "sh1ny"
parent: "c-0501b8c76b557a241f121c86d1eaa5ff"
depends: []
design: ["c-0501b8c76b557a241f121c86d1eaa5ff#context","c-0501b8c76b557a241f121c86d1eaa5ff#decisions","c-0501b8c76b557a241f121c86d1eaa5ff#interactions","c-0501b8c76b557a241f121c86d1eaa5ff#state","c-0501b8c76b557a241f121c86d1eaa5ff#limits","c-0501b8c76b557a241f121c86d1eaa5ff#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":null,"channel":"cli","at":"2026-12-20T16:04:10Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T16:22:19Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T16:29:39Z","reason":"Kept .dandori-setup.lock across install, failure, and uninstall in lib/src/setup.dart (fcb937e), added test/setup_lock_persistence_test.dart, and updated docs/install.md; CI run 50649994221 passed on windows-latest, macos-latest, and ubuntu-latest."}
complexity: "involved"
seal: {"metadata":"8b0312aa3b01597ed0d1d8de2f772a4e058c7e82be37573733d96bec03eb669a","structure":"008536c356805fa23b10f6e507ba5de9b50fbfb0ebbb78a9cfdc59c7ad10fe18","Triage":"76c639344f35cf9a31679c71943fb641abbd9b90afacca79a845222004837687","Design detail":"ece1c386907fb7750f878e11842ffc46b8deaab1dfa9185b9e32ac81897fe0b8","Work":"c4b83c4c39199f27663b3566f7ba551cae163a921965d3b34cac9cf550d9e760","Acceptance":"dae219fa4dc5724cf36548c4caaf644fbd72604c461215e7e7be44b5a05d7f40","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Keep the project lock file across install and uninstall. Prove a publisher using a previously opened handle excludes a new setup process until release.

## Triage

components: no | lib/src/setup.dart:1022 | Both operations already share the same private lock and journal helpers in setup.
state: yes | lib/src/setup.dart:887 | Recovery needs creation evidence not present in older install journals.
concurrency: yes | lib/src/setup.dart:2396 | Deleting the path after unlock can split publishers across two files.
boundary: no | lib/src/setup.dart:1534 | The existing local journal stays private to setup. No new caller, permission or input path.
volume: no | lib/src/setup.dart:1606 | One boolean and one persistent empty file per checkout. No scan or polling.
harm: yes | lib/src/setup.dart:2174 | Wrong ownership can remove a user file. Overlapping publication can leave mismatched receipts and content.

## Design detail

context: c-0501b8c76b557a241f121c86d1eaa5ff#context
decisions: c-0501b8c76b557a241f121c86d1eaa5ff#decisions
interactions: c-0501b8c76b557a241f121c86d1eaa5ff#interactions
state: c-0501b8c76b557a241f121c86d1eaa5ff#state
limits: c-0501b8c76b557a241f121c86d1eaa5ff#limits
verification: c-0501b8c76b557a241f121c86d1eaa5ff#verification

## Work

Keep the project lock file across install and uninstall. Prove a publisher using a previously opened handle excludes a new setup process until release.

## Acceptance

- After an interrupted first install and successful retry, uninstall removes the newly created AGENTS.md. A pre-existing empty file stays empty and user bytes outside the block survive removal.
- Repeated recovery keeps creation evidence. Legacy journals cannot claim an existing file without proof. Invalid new evidence or unexpected instruction bytes refuse recovery without overwriting user data.
- Install and uninstall leave one reusable lock file. While an earlier opener holds its exclusive lock, a competing publisher exits 3 with setup.locked and makes no publication. After release the same command succeeds. A preview in a fresh checkout creates no lock.

## Notes

None.
