---
format: 2
id: "t-6d0ebfd75794ee6f2df8852f0d37b804"
kind: "task"
status: "done"
summary: "Recover every durable publication prefix"
parent: "s-1ea78aefa7b5ac86963fc90191975418"
depends: ["t-bdb5b82644851d1366449f6e6126a639","t-af6e7b9256d733a7f1d12983154b1ca6"]
design: ["p-a4006ff9ce317028e70d65366aa7c545#context","p-a4006ff9ce317028e70d65366aa7c545#decisions","p-a4006ff9ce317028e70d65366aa7c545#interactions","p-a4006ff9ce317028e70d65366aa7c545#state","p-a4006ff9ce317028e70d65366aa7c545#limits","p-a4006ff9ce317028e70d65366aa7c545#verification","p-a4006ff9ce317028e70d65366aa7c545#modules","p-a4006ff9ce317028e70d65366aa7c545#scope","p-a4006ff9ce317028e70d65366aa7c545#sources","p-a4006ff9ce317028e70d65366aa7c545#stores"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T11:13:35Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T13:56:57Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:01:45Z","reason":"Mapped StorageException during parent, release child and repair writes to exit code 3 with store.write_uncertain and the affected record ID. CI run https://github.com/sh1ny/dandori/actions/runs/50634208862 passed on ubuntu-latest, windows-latest and macos-latest."}
complexity: "complex"
seal: {"metadata":"305cee2d15a625c4d03489f3c7ea3934c1140e55c04506f4b3296610f9371141","structure":"06d510542c6aacd16f49ea67a3f3f695147d8ec9ee1c1703bb7b3c3e8f30bd54","Triage":"feff85056e1ff7aab619c7e1a6a4ec5f89bb4fb755d1e4733b77e2299e5af7fa","Design detail":"722db0871ac8269ad1b06d471ff4636f6e99e54cb02ebe6795094d4c89173d70","Work":"55b856b40162d46767a7302224ae1cd1e67b8321505fc6a84f3bb7123eb115b0","Acceptance":"e687aafe09e1c23b8edb229d298959d35353e150439f03043cfb4814182ea794","Notes":"d6977ee9095afd8d550ff2fee17846fafa2745221ef3f2c3a0d4ebd8fef60e03"}
---
# Recover every durable publication prefix

## Triage

components: yes | lib/src/engine.dart:3832 | Guard and receipt projection share ordering.
state: yes | lib/src/engine.dart:3832 | Parent is durable before children.
concurrency: yes | lib/src/engine.dart:3832 | A successor may observe a prefix.
boundary: yes | lib/src/engine.dart:3832 | Storage can lose an acknowledgement.
volume: yes | lib/src/engine.dart:3832 | One create per missing child.
harm: yes | lib/src/engine.dart:3832 | Rolling back erases observed approval.

## Design detail

context: p-a4006ff9ce317028e70d65366aa7c545#context
decisions: p-a4006ff9ce317028e70d65366aa7c545#decisions
interactions: p-a4006ff9ce317028e70d65366aa7c545#interactions
state: p-a4006ff9ce317028e70d65366aa7c545#state
limits: p-a4006ff9ce317028e70d65366aa7c545#limits
verification: p-a4006ff9ce317028e70d65366aa7c545#verification

## Work

Publish the parent receipt first and ordered children only after full validation in both transition paths. Treat failed acknowledgements as uncertain and reconcile on a fresh invocation. Exercise both pass and owner acceptance, including restart during repair.

## Acceptance

- A failed or uncertain write stops publication, names the operation and advises rereading. Never return success or retry effects on failure.
- Every before/after cut, including a lost last reply, converges from stored rows alone without new IDs, duplicate events or replaced siblings. Parent hints follow complete publication.
- Real Markdown restart keeps existing bytes and handles an occupied child path without overwriting it.

## Notes

Baseline: test/guard_prefix_test.dart. Keep locked inputs unchanged.
