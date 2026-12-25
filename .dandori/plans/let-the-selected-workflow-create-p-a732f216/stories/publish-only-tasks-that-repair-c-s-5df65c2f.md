---
format: 3
id: "s-5df65c2fa3ebf818a39be6f6879fab6b"
kind: "story"
status: "open"
summary: "Publish only tasks that repair can reproduce"
parent: "e-88f0dc28d6ffc880837c03e9ef86ff08"
depends: []
design: ["p-a732f2166ec53a5d400c230b04f2ad39#context","p-a732f2166ec53a5d400c230b04f2ad39#decisions","p-a732f2166ec53a5d400c230b04f2ad39#modules","p-a732f2166ec53a5d400c230b04f2ad39#interactions","p-a732f2166ec53a5d400c230b04f2ad39#state","p-a732f2166ec53a5d400c230b04f2ad39#changes","p-a732f2166ec53a5d400c230b04f2ad39#locks","p-a732f2166ec53a5d400c230b04f2ad39#limits","p-a732f2166ec53a5d400c230b04f2ad39#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:07:53Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T15:11:27Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"e08b4c473154fae1ac76dd70e45b3aae19087fab","red":"Production: 9 pass, 18 fail. Release and repair bypass the selected producer. Publication: 3 pass, 13 fail. The engine can overwrite evidence or publish tasks that repair cannot reconstruct.","files":[{"path":"test/seam_release_production_test.dart","mode":"100644","blob":"782bc534b2e939963a8df38eb39e1e24636fa423","bytes":5854,"sha256":"3bba2b2b7549d0ee41cff422466a966fb7be05c1c8f356ad64f2afe96b04098a","task":"t-db024af50f626b414fbb42425471c15a","introduced":true},{"path":"test/seam_release_publication_test.dart","mode":"100644","blob":"06c8b099ab90ade7ec047da05763c5c5ae91f1bd","bytes":7846,"sha256":"2d8df30f0fb5d05e3d2accdc695bc25a2d7cc621aafc470e6ab81d606938a0a7","task":"t-cfa85ad0f2d6bac791dd9a366274894b","introduced":true},{"path":"test/support/seam_release_codec.dart","mode":"100644","blob":"96e486494309656e94663d9efc45e476d889591c","bytes":1340,"sha256":"2c3a1db68ed998a870662c6f2ac9c7c8298e10f4a981491b75fd579e3ee269f3","task":"t-db024af50f626b414fbb42425471c15a","introduced":true},{"path":"test/support/seam_release_d6dfad4.json","mode":"100644","blob":"f8e48f8107ed30d419c614473eb5eb4e806e0a6d","bytes":13454,"sha256":"fde658793d4539aca581dadc527b767faab1f281d8da2560ac438c1ae62c6ab3","task":"t-db024af50f626b414fbb42425471c15a","introduced":true},{"path":"test/support/seam_release_wire.dart","mode":"100644","blob":"1108f797281118313739f777ef390384928cfed5","bytes":3902,"sha256":"43a37693c8b5df47bffa08f2b7522e4c72b51025ae67230270a16d07005a983b","task":"t-db024af50f626b414fbb42425471c15a","introduced":true}],"manifestDigest":"b8dfc3b4a26d7b2ee2f49d84c32bb53c36e8b43009e8d7957c6486a36877dd6c"}}
seal: {"metadata":"e877da213cd761f5d28bc138867c5f6368b11cea12b30c219a97bf1ae528d0b4","structure":"8846ecc8a84ba2416f159c724a8f51dbd9db98abdc952788017f643026956939","Scenario":"f0e0b6deb288decc0461505d074b24fcc90040f0a555b64f5db7b0ca8cb1238b","Acceptance":"1b519dfb97a64299f76c09fb46efa33e7561c9412ca67420ba0bde92e36f1941","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Publish only tasks that repair can reproduce

## Scenario

Start code only after the settings story is reviewed and finished. A writer can stop after the parent and another can still finish the same batch.

## Acceptance

- Both publication tasks pass. Check the golden rule, unchanged policy bytes, locked grants, ordered output and plan acceptance by hand as in Design#verification.
- Report frozen replay comparisons, both directions of interrupted-store compatibility, integrated CLI check, CI on all three systems and size against Design#limits before merge.

## Notes

None.
