---
format: 3
id: "s-59d31c8129db8301d7444070b1f85c41"
kind: "story"
status: "open"
summary: "Bind lock settings and consumers by format"
parent: "e-bd79616a3986c95ee9715e24479f91d8"
depends: []
design: ["p-b231681eeca32feb60a5f7092b291df2#context","p-b231681eeca32feb60a5f7092b291df2#decisions","p-b231681eeca32feb60a5f7092b291df2#modules","p-b231681eeca32feb60a5f7092b291df2#interactions","p-b231681eeca32feb60a5f7092b291df2#state","p-b231681eeca32feb60a5f7092b291df2#limits","p-b231681eeca32feb60a5f7092b291df2#verification","p-b231681eeca32feb60a5f7092b291df2#patches","p-b231681eeca32feb60a5f7092b291df2#changes","p-b231681eeca32feb60a5f7092b291df2#comparison"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T23:18:15Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T00:19:58Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"feba1ff834d07d371b1517a7d746e3f9b4cc8963","red":"seam_lock_format: 4 passed, 51 failed on format ownership, patches and diagnostics. seam_lock_proof: 14 passed, 3 failed on exported policy and reviewer thresholds.","files":[{"path":"test/seam_lock_format_test.dart","mode":"100644","blob":"7da4a2bc7515720fe3e091b62438adc05da2b6c3","bytes":19089,"sha256":"9645c2d15012fa06c707d1acfc87bb57f8bff46a602d6ddaeb33c772879a91a1","task":"t-43f2b421d4c78fe4e8d000782096db31","introduced":true},{"path":"test/seam_lock_proof_test.dart","mode":"100644","blob":"71c969e37ed29deeda81d373fc2e32fd6d9b06cf","bytes":20343,"sha256":"b8822bbb6a67bfc0395511f2b77bd090da17a5445a69f7db8fce27a7b9ec9e45","task":"t-66a1042c345d993fa690782b12ca11c2","introduced":true},{"path":"test/support/seam_lock_d797516.json","mode":"100644","blob":"58f7067df1c63bec8560bb55276254f30c827863","bytes":31503,"sha256":"fb225ab217d5b616419103ca97fadf9f0e7b168b5abbfa2250576929b0c22a17","task":"t-66a1042c345d993fa690782b12ca11c2","introduced":true},{"path":"test/support/seam_lock_output.dart","mode":"100644","blob":"851784d51ebfe54746707ccb5711e8a2a143ff31","bytes":4020,"sha256":"ec5451e24d9a70c1629df0306dd5d81b647c43b8ccca62e71163908331d22b47","task":"t-66a1042c345d993fa690782b12ca11c2","introduced":true}],"manifestDigest":"299999479f4d3f4863240bea29ab2706f40ddf2c6c01a1b079192f8a26214a25"}}
seal: {"metadata":"5242ca211b6d0e5e42e51cea5f45c71b04a551898aaee2820e00b90f8acd44c3","structure":"bcb0571e9a13060f347cd773749b1aabd3b0d52afc230717368d9546f6213ab5","Scenario":"57bfb49f4c85f8bbb8980b288064f90cc5a1c061d9b14e408dcbb2ba7c7281ca","Acceptance":"0874dc4a579636e1ae9e91e9be4d4405766aec4eba78b771768d3deaf8408c22","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind lock settings and consumers by format

## Scenario

An author patches one format without changing the others. A workflow with its own guard names does not inherit the shipped pairing rule.

## Acceptance

- Decode and validate the selected fragment and all bindings before providers. Cover every changed answer in Design#changes and document the author fixes.
- Existing graph and waiting calls still work. Live commands, approval and replay retain the captured proofs, comparisons and gate outcomes without migration.
- Finish this story on its reviewed code before starting the graph and guidance story.

## Notes

None.
