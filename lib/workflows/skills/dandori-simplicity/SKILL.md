---
name: dandori-simplicity
description: Review committed story changes for duplicated rules and avoidable complexity.
---
Check for duplicated rules or parallel code paths that can drift apart over time.

1. Look for logic that repeats policy already declared in workflow data, or engine branches that special-case default names.
2. Flag split validation or state updates where two copies of a rule can disagree.
3. Treat personal style preferences and minor naming suggestions as nonblocking advice.
4. Report a blocking finding only when structural duplication or contradiction creates a concrete maintenance or behavior defect.
