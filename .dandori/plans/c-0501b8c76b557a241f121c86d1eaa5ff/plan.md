---
format: 1
id: "c-0501b8c76b557a241f121c86d1eaa5ff"
kind: "change"
status: "review"
summary: "Keep AGENTS.md creation evidence through interrupted setup and preserve one project lock across publishers."
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T15:47:51Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T15:49:38Z","policy":{"level":"high","rank":3,"sources":["trigger:state=yes(high)","trigger:concurrency=yes(high)","trigger:harm=yes(high)","work:involved(medium)","work:involved(medium)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"cd33434939af861c3e279767bf42fea1a59dd58ddeb6a05f7a21103d20a975ca"}]}}}
seal: {"metadata":"a1a628a3fcd9bf8a5a54af03615b1f4cccd2913cf9202865d81c8b158494d29c","structure":"08abb35eaa05e7b2107f7e0b28030133098b3d9d3de40d2afca1dc47f36350f3","Scenario":"395ffffc714a72083e091c5f8871707495a0a398d5232c8d43176dda0b561794","Risk":"71f9779fb325d568219933b9f1967e49d111613043015233aea8f7cfad105127","Work":"2995983b50c7ce9e8e4062854f5278aab74388e867e34e3d04b982f3e2872c19","Design":"bf2207977a5064401bf4deefcd0750f55acbb682d9060cee1423ffade812a7ad","Acceptance":"dae219fa4dc5724cf36548c4caaf644fbd72604c461215e7e7be44b5a05d7f40","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"0ba466b629e06194ce09c7642216c080b6564e060a7a5a2b3a74d7b7acce6feb"}
---
# Preserve instruction ownership and keep one setup lock

## Scenario

A maintainer installs Dandori in a checkout without AGENTS.md. Setup stops after writing the instructions but before recording ownership. Retrying succeeds, yet uninstall leaves an empty file. In the same checkout, overlapping setup commands can also publish through two different locks.

## Risk

Users: Maintainers who retry interrupted installs or run setup from more than one process in a checkout.
Threats: Guessing ownership can delete a pre-existing file. Two publishers can interleave writes to instructions, skills, journals and receipts.
Scale: One local project lock and one extra boolean per install journal, independent of the number of skill roots.
Good enough: A retry preserves proven creation without claiming user files. Only one cooperating process can publish at a time.

## Work

- involved | Journal whether setup created AGENTS.md and restore that ownership on retry. Cover interrupted installs, pre-existing files and edits before uninstall.
- involved | Keep the project lock file across install and uninstall. Prove a publisher using a previously opened handle excludes a new setup process until release.

## Design

### [triage] Setup publication

components: no | lib/src/setup.dart:1022 | Both operations already share the same private lock and journal helpers in setup.
state: yes | lib/src/setup.dart:887 | Recovery needs creation evidence not present in older install journals.
concurrency: yes | lib/src/setup.dart:2396 | Deleting the path after unlock can split publishers across two files.
boundary: no | lib/src/setup.dart:1534 | The existing local journal stays private to setup. No new caller, permission or input path.
volume: no | lib/src/setup.dart:1606 | One boolean and one persistent empty file per checkout. No scan or polling.
harm: yes | lib/src/setup.dart:2174 | Wrong ownership can remove a user file. Overlapping publication can leave mismatched receipts and content.

### [context] Two gaps at 8cffe29

Install writes the journal, publishes skill roots, replaces instructions, then writes the project receipt. After a stop before that receipt, the recognized block looks like a clone. Its digest proves what the block is, not who created the file. Separately, a process can open the lock during another run, acquire it after unlock, then lose the directory entry to the previous run's cleanup. A newcomer can lock a different file at that name.

### [decisions] Keep evidence and lock identity

Store instructionsCreatedFile in each new install journal. Keep the receipt format and uninstall deletion rule unchanged. Keep .dandori-setup.lock in the project root even after uninstall or failure. Its presence does not indicate a busy project; the OS lock does. Do not retry, wait, or remove a supposedly stale lock.

### [modules] Private setup helpers

Only lib/src/setup.dart and its tests change. The journal reader and writer own the optional boolean. Install preflight compares the current bytes with the recorded states and passes proven ownership through the instruction transform into the plan and project receipt. The transform must not discard that proof solely because the receipt is absent. Both install and uninstall continue to run their publication actions through _withProjectSetupLock. No new public API or production fault switches.

### [interactions] Recover before publishing

Under the existing lock, validate journal operation, targets and instruction hashes before writing. For a new journal, absent input is a real before state, not permission to skip the check. If still before, plan normally. If already after, use the journaled ownership for the matching managed block, including when before and after coincide on a second recovery. Retain the block recognition checks. Refuse an unexpected third state without changing the file or clearing the journal.

Write the resulting flag with the initial journal and each progress update, including on repeated interruptions. Publish the receipt before clearing the journal. Keep previews read-only. On every exit unlock and close the handle without unlinking its path. Keep existing link and non-file refusals and return setup.locked (exit 3) on contention before the action runs.

### [state] Ownership is local

A fresh creation records true; insertion into an existing file, even an empty one, or adoption without proof records false. Preserve ownership already established by a valid receipt. A legacy journal without the flag remains readable but cannot by itself prove creation. Reject a present non-boolean flag or missing after digest for the new install evidence as invalid journal data. Never infer ownership from a known block alone. On uninstall delete only an owned file with no bytes left outside the block, including no BOM.

### [limits] Cooperating processes only

The lock protects processes using the same stable path, not external deletion or older versions that unlink it. Do not change Claude hooks, marker parsing, root cleanup, journal replacement, unrelated field decoding or the skill publication order.

### [verification] Stop and hand off deterministically

Use test/setup_instruction_recovery_test.dart for the first task. Interrupt receipt publication through scoped file I/O after AGENTS.md lands. Retry and uninstall, checking absence versus an empty existing file, preserved outside bytes, legacy evidence and changed input. Use test/setup_lock_handoff_test.dart for the second. Open another real handle during publication, acquire it after the first command returns, and run a separate CLI process against the same checkout. Check its diagnostic and unchanged output files, then release and confirm successful publication. Wait for process exit and handle closure, never a delay.

## Acceptance

- After an interrupted first install and successful retry, uninstall removes the newly created AGENTS.md. A pre-existing empty file stays empty and user bytes outside the block survive removal.
- Repeated recovery keeps creation evidence. Legacy journals cannot claim an existing file without proof. Invalid new evidence or unexpected instruction bytes refuse recovery without overwriting user data.
- Install and uninstall leave one reusable lock file. While an earlier opener holds its exclusive lock, a competing publisher exits 3 with setup.locked and makes no publication. After release the same command succeeds. A preview in a fresh checkout creates no lock.

## Open questions

None.

## Notes

From s-31018628, findings 1.correctness.2 and 1.adversarial.1. Lock each regression suite to its generated task after owner acceptance.
