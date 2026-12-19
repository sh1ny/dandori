---
name: dandori-adversarial
description: Probe committed story changes for interruptions, ordering faults, and broken assumptions.
---
Look for an ordinary interruption, bad ordering, or mistaken assumption that defeats the intended outcome.

1. Trace crashes, partial writes, stale snapshots, retries, and reordered or repeated calls across process and storage boundaries.
2. Check whether invalid, missing, or replayed inputs can bypass a gate or corrupt durable history.
3. Verify cleanup and recovery paths when an operation stops partway through.
4. Cite the exact line where the assumption fails and state the sequence that triggers it.
