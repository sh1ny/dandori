---
name: dandori-security
description: Review committed story changes against stated trust and permission boundaries.
---
Verify that the change enforces the stated trust, authorization, and path boundaries.

1. Check actor and owner restrictions, symlink or path traversal defenses, credential isolation, and untrusted input parsing.
2. Confirm that plugins, providers, and external inputs cannot forge protected fields, bypass approval channels, or alter records directly.
3. Verify that sensitive values such as tokens or raw external answers are never logged or persisted in records.
4. Report any concrete boundary bypass as a blocking security finding with its trigger and impact.
