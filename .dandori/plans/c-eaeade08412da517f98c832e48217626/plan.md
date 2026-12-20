---
format: 1
id: "c-eaeade08412da517f98c832e48217626"
kind: "change"
status: "review"
summary: "Verify every installed skill companion against a per-file pin before setup writes."
owner: "sh1ny"
assignee: "sh1ny"
parent: null
depends: []
design: []
history:
  - {"action":"create","to":"draft","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:01:29Z"}
  - {"action":"submit","to":"review","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:01:48Z","policy":{"level":"high","rank":3,"sources":["trigger:components=yes(medium)","trigger:state=yes(high)","trigger:boundary=yes(high)","trigger:harm=yes(high)","work:involved(medium)","work:involved(medium)"],"acceptance":{"acceptanceMinimum":"medium","acceptanceMinimumRank":2,"sources":[{"name":"default.yaml","sha256":"5093e1b099c14af87f8ff73a7f193a5e94ee79db7502343d591c7cc232068f7b"}]}}}
seal: {"metadata":"e9018bdba54e254f660b1c9b32f21915503bba1bd7b7e1e3b2bf28ffb48b892d","structure":"08db82f6fd93458802a8a11d076723cb66fabed95250ce424d3c341ca67d6949","Scenario":"e21002dfc41fca9860c4f3c46a98a31472cd0d14a5bddef4729174d9923936a7","Risk":"c091e694793fbe062be8e703dd65cbd13e713410c22511048f4c63f0cc9a6598","Work":"dee1632575f93baf34d88a6af764e25d8f5ed3b6fb942a18bb2718756be9a1c0","Design":"8d93ad4b054f39142b66bf2cc10a71705e27e046183d9bd1367bc7bf18c0a0ef","Acceptance":"84442283e95fb8a7a0bbb1f6b61a0ba1d9aafa2bd2d17ea6a70ec7e9d0757037","Open questions":"6ad83a5b6deafdc2575c868ac1289144220804ed31fc312ae82650c8566d3cd5","Notes":"10c42d4794f8e307616ed4fae2ba962d2961db9f78cd4fa62f0b709244a90d1c"}
---
# Pin skill companion files

## Scenario

A workflow author reviews a skill and pins it. Changing only pass-code.json currently changes what setup installs without changing the pin. The next load must reject that substitution before setup writes anything, and tell the author how to pin reviewed bytes.

## Risk

Users: Workflow authors and agents installing bundled or project skills.
Threats: A changed or extra companion can supply unreviewed instructions or examples under a trusted version. Pins do not authenticate an author who can replace the workflow too.
Scale: Small UTF-8 files directly beside each SKILL.md, two JSON examples today, shared by up to two install roots.
Good enough: Every installed file matches its declared name and normalized digest before publication. Existing single-file workflows and clean installs upgrade without deleting receipts or losing local edits.

## Work

- involved | Pin and validate each companion at workflow load, migrate the bundled code-review skill and exercise missing, extra, malformed and changed resources.
- involved | Read declared companions beside disk skills and verify setup installs only validated files, respects versions and preserves local edits across upgrades and retries.

## Design

### [triage] triage

components: yes | lib/src/workflow_loader.dart:188 | Workflow compilation, resource resolution and setup must agree on the file set.
state: yes | lib/src/setup.dart:844 | Existing receipts record the main file and companions separately and must survive the upgrade.
concurrency: no | lib/src/setup.dart:356 | Keep the current publication order and recovery protocol; no new writer or lock.
boundary: yes | lib/src/skills.dart:183 | Supplied bytes cross from a workflow layer into agent instructions.
volume: no | tool/bundle_default_workflow.dart:30 | Only direct skill files already in the bundle or named by the workflow are needed.
harm: yes | lib/src/setup.dart:775 | Unreviewed content could steer an agent; a mistaken upgrade could overwrite a local edit.

### [context] context

The generator bundles all direct files. resolveWorkflowSkills checks only SKILL.md, then attaches safe direct siblings without checking their hashes. Setup writes those strings and records their individual hashes after the fact. Disk collection currently reads only SKILL.md. The development skill installer is unrelated.

### [decisions] decisions

Keep sha256 as the SKILL.md pin. Add optional companions to a skill row: a list of {name: pass-code.json, sha256: <64 lowercase hex digits>} entries. Omission means none. This reuses the per-file identity already used by receipts, native setup and existing pin checks; no aggregate hash, receipt rewrite or second pin format. Pin both shipped JSON files, bump dandori-code-review from 1.2.0 to 1.2.1 and regenerate the bundle. Leave other pins alone.

### [modules] modules

The workflow loader checks declarations and keeps immutable pins on SkillSpec. Skill resolution owns the comparison: given a skill and its layer's resources, return only verified normalized instructions and files plus the paths for snapshot checks, or fail the load. Share name validation with disk collection. Setup consumes resolved text, never reopens sources to publish. Keep file access and local edit checks in setup. Test loadWorkflow with in-memory resources and setup through its CLI; no new provider or public command.

### [interactions] interactions

Resolve against the directory's supplying layer, including patch replacements. For bundle and supplied resource maps require exact agreement with installable direct siblings. For disk inputs read only declared siblings through the same safe regular-file checks as SKILL.md; never start installing arbitrary neighboring files. Include all reads in revalidation. Reject invalid pins, missing files, unpinned resources and mismatches before staging, journaling or writing either root. Identify skill and file; for unpinned or mismatched content direct users to inspect it, compute SHA-256 over LF-normalized UTF-8, update companions and bump the skill version. Never bless observed bytes automatically.

### [state] state

Keep the receipt's sha256 and installedSha256 and the journal's main-file digests unchanged in meaning. Compare the desired companion hashes to the receipt's files as well as the main pin for the same-version check. A clean prior 1.2.0 install upgrades normally. A changed managed file is not authorization to overwrite it. Missing managed files remain repairable; an interrupted install must not report success with missing or wrong companions. Repeating a completed setup writes nothing.

### [limits] limits

Use the existing safe ASCII single-segment rule. Reject duplicate or case-colliding names, aliases of SKILL.md, traversal and links on disk. Reject unknown entry keys, invalid UTF-8 and NUL. Normalize CRLF to LF before hashing and installing, preserving trailing newlines. No recursive assets, new binary support, automatic repinning or changes to development skills.

### [verification] verification

Use new sibling suites for the two bullets. In memory, load valid CRLF resources, then change, remove, rename or add one sibling without touching SKILL.md. Check old pins and invalid declarations. Through setup verify bundled pins against both installed examples, a second no-op, project and patch resolution, failure before publication, upgrade/version checks and edit preservation. Keep existing main-file, recovery and bundle checks green.

## Acceptance

- A single-file skill still loads unchanged. With companions, each installable name and normalized digest must match; changing only a companion fails load with the affected file and actionable repair guidance.
- Both bundled examples install with verified pins. Project and patch skills can install explicitly pinned siblings without reading unrelated files. A bad source leaves both roots untouched.
- A clean old installation upgrades and reruns with zero further writes. Same-version content changes and local edits are refused, not silently adopted. Recovery cannot certify an incomplete file set.

## Open questions

None.

## Notes

The two tasks are generated on release. Lock the new suites against their generated IDs before starting work.
