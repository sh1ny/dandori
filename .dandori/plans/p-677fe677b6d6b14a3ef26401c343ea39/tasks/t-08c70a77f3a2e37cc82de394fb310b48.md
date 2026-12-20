---
format: 2
id: "t-08c70a77f3a2e37cc82de394fb310b48"
kind: "task"
status: "done"
summary: "Resolve verdict citations against the right snapshot"
parent: "s-92820329d410f94a36917369a87829fe"
depends: ["t-e4905d154961788cadf85aea13b2bfd5"]
design: ["p-677fe677b6d6b14a3ef26401c343ea39#context","p-677fe677b6d6b14a3ef26401c343ea39#decisions","p-677fe677b6d6b14a3ef26401c343ea39#interactions","p-677fe677b6d6b14a3ef26401c343ea39#state","p-677fe677b6d6b14a3ef26401c343ea39#limits","p-677fe677b6d6b14a3ef26401c343ea39#verification","p-677fe677b6d6b14a3ef26401c343ea39#modules","p-677fe677b6d6b14a3ef26401c343ea39#review-scope"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-20T10:58:31Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T11:29:12Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-20T11:36:24Z","reason":"Implemented verdictCitations in comparison_scope.dart with reviewed-tree HEAD gate, cumulative reuse when roundBase equals base, and single-pass indexing; routed prepareCodeReviewVerdictAsync through it. semantics_citations_test.dart, semantics_bases_test.dart, and ad90e01 corpus passed locally; CI run 50619613508 passed on Windows, Ubuntu, and macOS."}
complexity: "complex"
seal: {"metadata":"a548c60f04c3d645ecf28aa2106ec235a96685fd63c31785530e5c9145936cb6","structure":"b4727d08746ddc5224d47e5ce92e6090fd5e9a57f1561e4cf31af6b7c211f3d8","Triage":"30df3243b734d6c60854db4eb8f753de3f06fac11020a6d1e2f8259e2c8ba67d","Design detail":"66c6a9d846bf801c04114f3cde348ffc2b37bb918294086a74269d572e09b658","Work":"4a02b44bf2a627e3f36f8dfacc5a43e736f8bd7231c57673f4c0146ab176d0cc","Acceptance":"1bdd8cda06e424f183900a7741918069bf072971dd492776366008116680067a","Notes":"d12f96566347613102c1625ad084ba6293cf852843c20e82c28bc6c2e65c17da"}
---
# Resolve verdict citations against the right snapshot

## Triage

components: yes | lib/src/code_review.dart:2051 | Checks consume packet coordinates
state: yes | lib/src/code_review.dart:2051 | Scope is sealed with each finding
concurrency: yes | lib/src/code_review.dart:2051 | HEAD can differ
boundary: yes | lib/src/code_review.dart:2051 | Citations are untrusted
volume: yes | lib/src/code_review.dart:2051 | Index both diffs once
harm: yes | lib/src/code_review.dart:2051 | A wrong side can hide a blocker

## Design detail

context: p-677fe677b6d6b14a3ef26401c343ea39#context
decisions: p-677fe677b6d6b14a3ef26401c343ea39#decisions
interactions: p-677fe677b6d6b14a3ef26401c343ea39#interactions
state: p-677fe677b6d6b14a3ef26401c343ea39#state
limits: p-677fe677b6d6b14a3ef26401c343ea39#limits
verification: p-677fe677b6d6b14a3ef26401c343ea39#verification

## Work

Add verdict scope lookup to the comparison module. Route live validation through it and preserve the reviewed-tree HEAD gate. Reuse the cumulative comparison for identical ranges. Keep tree_changed: isolation needs per-story branches, outside this work.

## Acceptance

- Round one accepts only cumulative edits. Later old lines require round membership even at coincident coordinates. New lines and EOF use the union but only round membership sets scope.
- Reject invalid side, path, metadata line, opaque and missing objects. More findings or roles do not cause more Git reads.

## Notes

Planner suite: test/semantics_citations_test.dart. Keep existing coverage running. Do not edit the locked suite or engine.dart and store.dart; escalate a wrong test to the planner and owner.
