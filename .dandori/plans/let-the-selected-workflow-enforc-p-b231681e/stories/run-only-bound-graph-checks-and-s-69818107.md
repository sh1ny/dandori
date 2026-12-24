---
format: 3
id: "s-698181072017bef3c15071d999a91f0c"
kind: "story"
status: "open"
summary: "Run only bound graph checks and waiting priorities"
parent: "e-bd79616a3986c95ee9715e24479f91d8"
depends: []
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#graph","p-b231681eeca32feb60a5f7092b291df2#split","p-b231681eeca32feb60a5f7092b291df2#comparison","p-b231681eeca32feb60a5f7092b291df2#changes"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:18:18Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T00:20:01Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"feba1ff834d07d371b1517a7d746e3f9b4cc8963","red":"seam_lock_graph: 14 passed, 5 failed on graphInvariant ownership and dispatch. seam_lock_guidance: 18 passed, 7 failed on waitingPriority, counts and policy imports.","files":[{"path":"test/seam_lock_graph_test.dart","mode":"100644","blob":"6a75236d8758fbbb0ba9c8c3aa1535860889c7c5","bytes":14499,"sha256":"827c88ecd271374ce5a16fcfa488fca9635119c1297c37bf3199d37d6cac2b6f","task":"t-7875a6a0d4bc4c600ca4158fb87055af","introduced":true},{"path":"test/seam_lock_guidance_test.dart","mode":"100644","blob":"c76ba3db0dc42222e215dd6b2522f4291d5ed6cd","bytes":22610,"sha256":"ee6c486e9d02f1746536adf48dcd22aadaeffacf0bad8e5d695a4424abe2eff0","task":"t-18e8db2c22422a0539de67f694858ec5","introduced":true},{"path":"test/support/seam_lock_counts.dart","mode":"100644","blob":"4dc6a3778bbc0de0c5456fe3c0347874ab898665","bytes":4370,"sha256":"c5d709c003d3db9a3ad4aa4b0ca154e4694f576ca517ebff72ee3c6715844ab4","task":"t-7875a6a0d4bc4c600ca4158fb87055af","introduced":true}],"manifestDigest":"4ca7847245e79a23570c2607fb4d40b804d1df00f53a368cfa565e3f6b9e3cf5"}}
seal: {"metadata":"fcb7554950f3e80f28e7693b5e99acd23f6d868119203709d13eebe6748a9b8d","structure":"888e8f34eaa314d0e72e0fe84219c6145c47589d29d924f10628fd20898cd344","Scenario":"9baccc4c03eb1f8a2b40adfc52de831e7b45e90ae0075f3610aa571300ec64ac","Acceptance":"97ac8fa72bbfa00b43664c9a484f1c2415e507834667f7990b6f7e39ac8eaaf1","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Run only bound graph checks and waiting priorities

## Scenario

After the format story is reviewed and finished, remove both remaining core calls. A waiting parent still names the right command and every sealed claim still counts.

## Acceptance

- Check all formats once per bound invariant, retain ordered refusals and preserve main guidance and work counts. No core path reaches shipped lock or comparison policy.
- Compare frozen merged-main replay against itself then this candidate outside tests as in Design#verification. Report SHAs, inventory digest, records, prefixes and zero differences. Run CLI check on the integrated store.
- Recount code, docs, tests, generated files, records and review tokens per Design#limits. Require Windows, macOS and Linux CI and review the import budget and golden rule before merge.

## Notes

None.
