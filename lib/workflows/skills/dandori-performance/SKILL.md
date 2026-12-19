---
name: dandori-performance
description: Review committed story changes for repeated work and unbounded memory growth.
---
Trace repeated work, I/O volume, and memory growth at the scale stated in the plan's Risk bar.

1. Look for quadratic scans, repeated parsing or hashing inside loops, or full-history copies where a single pass suffices.
2. Check that retained records, packets, and diffs stay bounded and do not embed large blobs or unbounded history copies.
3. Treat micro-optimizations and style preferences as nonblocking advice.
4. Report a blocking finding only when growth or repeated work causes a concrete failure or resource exhaustion at the stated scale.
