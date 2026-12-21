---
format: 3
id: "s-91dae5580fe192aa028368eadb537ddd"
kind: "story"
status: "open"
summary: "A maintainer can inspect every move, resume an interruption and recover a child Git placed under a migrated root."
parent: "e-3eb40b0390ee73edbb7982aab97722e0"
depends: []
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history","p-fe7e20e0669b9b57f964ee0507805ac3#index"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:07:08Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:19:33Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"85466a60e64623706add3ea66ea3875a7db86ab7","red":"Each mise run test -- <file> exited 1 on Windows. test/readable_preview_test.dart: 5 failed (migration unknown for long path, tracked occupant, preview, pending and drift); test/readable_resume_test.dart: 7 failed (no resume or pending staging recognition); test/readable_merge_test.dart: 2 failed (no merged child recovery or refusal preflight); test/readable_evidence_test.dart: 2 failed (no migration of sealed releases or Git fixture); test/readable_rollout_test.dart: 1 failed (rollout command unavailable)","files":[{"path":"test/readable_evidence_test.dart","mode":"100644","blob":"d4367aa895664a0eccab6e54bd03482c17cbf6cb","bytes":3477,"sha256":"54ff28150a4d4937785ad6ac47758e37f3e32b6685fec99592b3c6fc13a63181","task":"t-56a9276da3f447fba9d238991c41aefd","introduced":true},{"path":"test/readable_merge_test.dart","mode":"100644","blob":"03847b4c327187fff5ae9d73540039f2597bd41c","bytes":2010,"sha256":"af78ae3234e0227ee1db464d17f73b3bcd1c26bd6265f05ff811db3a80d7d509","task":"t-a14aeb4ae6a7e18ab78aa1687609a55e","introduced":true},{"path":"test/readable_preview_test.dart","mode":"100644","blob":"6d1ad0a15e2737149b859c75bc63464789b039b6","bytes":5255,"sha256":"a771b1acf3bc2bf4f07ed9659c2e4c2740b35f9958313a94dbb01c8a27a68f37","task":"t-2276fb8d4574e21d2bcf2dee98359bae","introduced":true},{"path":"test/readable_resume_test.dart","mode":"100644","blob":"704efb0d7094faccf1dcccd4aad5875965bdca90","bytes":2742,"sha256":"8d28d73e84cfb45414251d5acc0f13f12969fdef8ead2ea062ad0c3ffd567777","task":"t-f4b8c5be53c77a70a6d48bab76af4dd6","introduced":true},{"path":"test/readable_rollout_test.dart","mode":"100644","blob":"2eb4ae39031d2485aeb278eca1d5c771f4e135a8","bytes":1206,"sha256":"45a96e80adeae913fdf47fbdd9faf67cc8f54e42e8e6023f4c91e641d526ae59","task":"t-c54dd206d8a3f202abe956d1eb0ec8bb","introduced":true},{"path":"test/support/readable_store.dart","mode":"100644","blob":"4174cc4e00ae0dced1d0750c35b17159a48a0765","bytes":4143,"sha256":"e836676de99adc741dfc2c15bbaf1aa26fa3ea62a2b070c87179f2602c1f431d","task":"t-2276fb8d4574e21d2bcf2dee98359bae","introduced":true}],"manifestDigest":"932da7767041aec74f95f4d8db7c695e465ffdc640d14785132c84840e2f8c98"}}
seal: {"metadata":"1457d1b474ab7cf834107f7289ec3a594ffad7f2efa17596604bd610782295bf","structure":"5cc9a07474f85afcd50467125bea469170656b23d9e6f8c8204538bb5d054f7e","Scenario":"8176dcad72478f4a5ce16ad1c9e2ae86cf7077dfdf11aa72dea4155579debabd","Acceptance":"16d747a77d93add1526ec2a14ab5198064f1637de8164fa858a83a6161731acf","Notes":"8d5667c7824bc220a3e6c4a9ce28b82873136fdb79935867c89b9f5183f22815"}
---
# Move existing records through the guard and verify the checkout

## Scenario

A maintainer can inspect every move, resume an interruption and recover a child Git placed under a migrated root.

## Acceptance

- Move only validated records under the project guard and verify the inventory before indexing.
- Migrate the complete merged checkout in an isolated commit with identical blobs and modes.

## Notes

Group 4 of four. Keep workflow policy in data. Finish with independent code review and checkout evidence.
