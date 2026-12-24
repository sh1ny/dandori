---
format: 3
id: "s-353681d04a9a77658a2c288579602d01"
kind: "story"
status: "open"
summary: "Declare editable fragments and migrate reviewers."
assignee: "sh1ny"
parent: "e-ddfe68bc4212c0921bccf897043f6548"
depends: []
design: ["p-2664e1516242c8c1aabd54672b412906#modules","p-2664e1516242c8c1aabd54672b412906#decisions","p-2664e1516242c8c1aabd54672b412906#changes","p-2664e1516242c8c1aabd54672b412906#errors"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T17:09:01Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-24T19:02:10Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"b93457bf49c1fde67dc75c8bda7026ea64cf307b","red":"6 pass, 34 fail: ModuleFragment lacks patchableIdList, legacy names grant append and diagnostics use parent locations.","files":[{"path":"test/seam_review_lists_test.dart","mode":"100644","blob":"ddf60c268503013a8d9384db098e4552e4aa66ce","bytes":14922,"sha256":"e49d96baf75cd779200b5597fa8a481f2d0e65048f6d4bc4eb92d743af6b2438","task":"t-19a1b1699778fae30fd7a598b5a64953","introduced":true}],"manifestDigest":"bd9e9c200a62bbff3778de4ad744c1ccf8b9cb91917feaba560f78de99a8c821"}}
seal: {"metadata":"4643649a62fde9f26e20f727a7a8b47b9bcc2c44d0a9b40e483d5f431b8e0de4","structure":"cb1d08f38f66771a7d66762a1e6adfcc4aa3944552fb924fa1d49781da46b485","Scenario":"d89e45ba0ac833883f3dd82a03d53bdc895e1adb6cff07dee2b16edf035c3a82","Acceptance":"60e08252fe56ae2afda16f6c0d81e4c8fe502a3aabaa3d7e88cd6dc30d872a7a","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Let modules opt lists into patching

## Scenario

An author patches reviewers and attachments, or a differently named list, without opening unrelated fragments.

## Acceptance

- Deliver the list and reviewer portions of Design#decisions, #errors and #changes through composition, disk and setup. Document the bool and migration.
- Review and finish on the reviewed code before another story changes code.

## Notes

None.
