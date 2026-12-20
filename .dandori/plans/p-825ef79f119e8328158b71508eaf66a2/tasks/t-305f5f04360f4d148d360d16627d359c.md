---
format: 2
id: "t-305f5f04360f4d148d360d16627d359c"
kind: "task"
status: "done"
summary: "Install or remove one local SessionStart group according to the saved Claude choice, without altering unrelated settings."
parent: "s-efb56adfd3e7ac849ce0695ef6852202"
depends: ["t-5ebcc2f0f29398b1b4ccbdd90fba5118"]
design: ["p-825ef79f119e8328158b71508eaf66a2#context","p-825ef79f119e8328158b71508eaf66a2#decisions","p-825ef79f119e8328158b71508eaf66a2#modules","p-825ef79f119e8328158b71508eaf66a2#interactions","p-825ef79f119e8328158b71508eaf66a2#state","p-825ef79f119e8328158b71508eaf66a2#limits","p-825ef79f119e8328158b71508eaf66a2#verification","p-825ef79f119e8328158b71508eaf66a2#installation","p-825ef79f119e8328158b71508eaf66a2#publication"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T13:10:19Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:45:49Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T14:56:57Z","reason":"Implemented lossless JSON span splicing for .claude/settings.local.json, exact argv-prefix identification, --no-session-hook/--session-hook flags, persistent claudeSessionHook preference, missing-hook reconciliation, and journaled recovery; verified CI green on run 50639969659 (d926136)."}
complexity: "complex"
seal: {"metadata":"8ad066c33244a16d64e7880c3c7b57688fc749e5d32f5efa12d5a2080cfa08aa","structure":"38b498d1003cd5e4833b6106a93ccf4c5eb1edca010df1cd32ff9e3c3aa54c7c","Triage":"0aa7c92b1a71cc96f7fdbfb23609e69d65ecefd37fbb3fb87c1669b066b815f6","Design detail":"85bad83de0d5d9cc1120e7e724c74b01b1243ab351040ef331df844479642d2b","Work":"7257911b29c826fe88c82693378d64fe8a6136d6795a496fe82723621fb20321","Acceptance":"a42c2488bfb852d543eff209a2cdb38c5725f70ec2b8040b57fa515932e36a5d","Notes":"a2a9981ebe692f94dbd9b19c29c5fb2a4792c7d227db1faf685c3624d95045c7"}
---
# Remember and reconcile Claude session hooks

## Triage

components: yes | lib/src/setup.dart:278 | Explicit targets differ despite shared roots.
state: yes | lib/src/setup.dart:278 | Store preference separately from presence.
concurrency: yes | lib/src/setup.dart:278 | Journal removal before preference publication.
boundary: yes | lib/src/setup.dart:278 | Claude executes local commands.
volume: yes | lib/src/setup.dart:278 | Bound JSON depth and document bytes.
harm: yes | lib/src/setup.dart:278 | Overmatching ownership can delete user hooks.

## Design detail

context: Omp shares a directory but must never opt Claude in.
decisions: A SessionStart command whose argv starts with the two exact tokens dandori prime is Dandori’s; anything else is unrelated. Compare parsed argv, not substrings or a shell prefix. Identification does not confer ownership: require an exact receipt-backed group to replace or remove.
interactions: Refuse altered, duplicate or unowned Dandori groups. An unrelated replacement stays untouched and the recorded hook is absent.
state: Save claudeSessionHook independently in .dandori-setup.json and journal the choice.
limits: Strict JSON, duplicate detection, depth 64, 1 MiB and lossless unrelated numbers.
verification: Exercise preview, deletion, disabled upgrades, re-enable, interrupted removal and argv lookalikes.

## Work

Implement the fixed local command, --no-session-hook and --session-hook, preview and help, lossless JSON transforms and journal integration. Reconcile missing groups, containers and files without receipt surgery. Preserve other hooks, settings, shared files and trust controls. Verify the installed command against a fixture session.

## Acceptance

- Only explicit enabled Claude installs or repairs exactly one hook. Omp does not install or remove one. Repeated enable is idempotent.
- Opt-out keeps skills and instructions, survives upgrades and crashes and resets on uninstall. Invalid flags write nothing.
- Missing hooks do not block uninstall or other targets. Refuse ambiguous edits without touching unrelated commands.

## Notes

Baseline: test/prime_hook_test.dart. Follow the epic review and release gates.
