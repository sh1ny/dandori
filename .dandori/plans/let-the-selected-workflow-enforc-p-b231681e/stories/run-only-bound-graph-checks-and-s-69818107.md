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
seal: {"metadata":"7fb6c7fc8f254770f74920574577c8b27db24d06bcf225b422514e44780ec6b3","structure":"888e8f34eaa314d0e72e0fe84219c6145c47589d29d924f10628fd20898cd344","Scenario":"9baccc4c03eb1f8a2b40adfc52de831e7b45e90ae0075f3610aa571300ec64ac","Acceptance":"97ac8fa72bbfa00b43664c9a484f1c2415e507834667f7990b6f7e39ac8eaaf1","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
