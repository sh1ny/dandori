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
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T04:37:46Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"6be9c36381f195795f26a833e901f2694983eb2b","red":"seam_proposal_policy_test: 49 pass, 5 fail; grants without approval refuse submission with code_review.acceptance_required instead of holding.","files":[{"path":"test/seam_proposal_policy_test.dart","mode":"100644","blob":"b259280811ed97304649c96bd179eac8805be574","bytes":18309,"sha256":"870efc9f9eef38e6c47e059dd9320177802024592e91a6264042954a225b62a2","task":"t-32f79b51a50be83df97dec1a83892316","introduced":true},{"path":"test/support/seam_proposal_9ae7354.json","mode":"100644","blob":"958b3f403d1161334924dc36c38a09ebe9a0e8a5","bytes":3507,"sha256":"96f688b4d2469bd4fab0b13cb551b3e173b273ddba63c5f26f5a6c3fd5c2d93e","task":"t-32f79b51a50be83df97dec1a83892316","introduced":true},{"path":"test/support/seam_proposal_counts.dart","mode":"100644","blob":"13e0089d9636f0edacb555c16d02ff6579562845","bytes":5211,"sha256":"b4bc3edc15f059fc40ec5a8f3ad66a1c04b4ca33efe3fb01d3c3e31e9b5ce268","task":"t-32f79b51a50be83df97dec1a83892316","introduced":true},{"path":"test/support/seam_proposal_output.dart","mode":"100644","blob":"9d713abd01cec506a12a7cec5d87359a6654d408","bytes":6292,"sha256":"8d38d0aafa40f81215f488925c46da8c147240992814646fca21c92afb0a9eb4","task":"t-32f79b51a50be83df97dec1a83892316","introduced":true},{"path":"test/support/seam_proposal_recovery.dart","mode":"100644","blob":"02234ecfbd9a07f7dd4f00276fb30fa3be750658","bytes":13484,"sha256":"4849cb3e00f3845ad2fc3b1a6a564e2161ff5740df315f52cb23f5bef65ea7c4","task":"t-32f79b51a50be83df97dec1a83892316","introduced":true}],"manifestDigest":"e40dfd0ef6739dbfddd5e7a2245301055703a0199d4b86017a06efadc3aeb5b8"}}
seal: {"metadata":"5eefdf6802ccb9a73b7c3b0b99d4b8866dcda4a89f642c69e94fa6b48725bee2","structure":"2af7f6793f510957cb7d3667d96cbd0ddd24453ce8c2329a087a403b79cf3ad4","Scenario":"39d4fd6c26e815e40dc46c9db65146fb21f2132c4d171ccd5babf88c7254bb8c","Acceptance":"9382e9d571c4a14ee3896ecf829adec1f0a2d65aa233048bb083b4cdf3b501f1","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
