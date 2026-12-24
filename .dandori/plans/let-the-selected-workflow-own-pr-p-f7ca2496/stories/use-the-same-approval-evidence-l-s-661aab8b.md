---
format: 3
id: "s-661aab8b734996b3dc62544ac3c6f889"
kind: "story"
status: "open"
summary: "Use the same approval evidence live and on replay"
parent: "e-bb4fa06b48625f0f3b6fa734fe59ef9c"
depends: []
design: ["p-f7ca24966485a4e2ff8e4191f41e290e#context","p-f7ca24966485a4e2ff8e4191f41e290e#decisions","p-f7ca24966485a4e2ff8e4191f41e290e#modules","p-f7ca24966485a4e2ff8e4191f41e290e#interactions","p-f7ca24966485a4e2ff8e4191f41e290e#state","p-f7ca24966485a4e2ff8e4191f41e290e#recovery","p-f7ca24966485a4e2ff8e4191f41e290e#changes","p-f7ca24966485a4e2ff8e4191f41e290e#split","p-f7ca24966485a4e2ff8e4191f41e290e#limits","p-f7ca24966485a4e2ff8e4191f41e290e#recheck","p-f7ca24966485a4e2ff8e4191f41e290e#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T04:00:18Z"}
seal: {"metadata":"faa72326e30b14844e9e1c96a62c671455f6d30e10624d2ee4096397a2f8baa4","structure":"2af7f6793f510957cb7d3667d96cbd0ddd24453ce8c2329a087a403b79cf3ad4","Scenario":"39d4fd6c26e815e40dc46c9db65146fb21f2132c4d171ccd5babf88c7254bb8c","Acceptance":"9382e9d571c4a14ee3896ecf829adec1f0a2d65aa233048bb083b4cdf3b501f1","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Use the same approval evidence live and on replay

## Scenario

After the threshold story is finished, an owner reopens a proposal, approves it or recovers an interrupted release without losing the original risk or sources.

## Acceptance

- Keep the captures, locks and source diagnostics in Design#verification. Document changed internal imports and any child grant on any step using needsCodeAcceptance. Only recorded approval counts.
- Outside tests compare frozen merged main with itself then the candidate. Report SHAs, inventory digest, record and prefix counts and zero differences. Run CLI check on the integrated store.
- Confirm Windows, macOS and Linux CI, protected suites, the import budget and the full diff and token recount before merge.

## Notes

None.
