---
format: 3
id: "s-4a22569fc4609a62477f5974486a4af0"
kind: "story"
status: "open"
summary: "Bind limits, target and transition evidence"
parent: "e-88f0dc28d6ffc880837c03e9ef86ff08"
depends: []
design: ["p-a732f2166ec53a5d400c230b04f2ad39#context","p-a732f2166ec53a5d400c230b04f2ad39#decisions","p-a732f2166ec53a5d400c230b04f2ad39#modules","p-a732f2166ec53a5d400c230b04f2ad39#interactions","p-a732f2166ec53a5d400c230b04f2ad39#state","p-a732f2166ec53a5d400c230b04f2ad39#changes","p-a732f2166ec53a5d400c230b04f2ad39#locks","p-a732f2166ec53a5d400c230b04f2ad39#limits","p-a732f2166ec53a5d400c230b04f2ad39#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:07:38Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T15:11:20Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"e08b4c473154fae1ac76dd70e45b3aae19087fab","red":"Limits: 6 pass, 30 fail. The engine reads bounds instead of the selected module. Target: 4 pass, 22 fail. The engine reads the child settings and decides which edges require release evidence.","files":[{"path":"test/seam_release_limits_test.dart","mode":"100644","blob":"3ea2c452c9e21667c3aa4e395906919363f5d4ac","bytes":9932,"sha256":"cfe4bfe43c6391b76764b2cc42e5ef817b06184295c66cc04de5b5aea5f69e5b","task":"t-63d91d5b754230e9650a08e7d506da61","introduced":true},{"path":"test/seam_release_target_test.dart","mode":"100644","blob":"f3c58d22a2168359515ae2f09cbfeabb14ddf596","bytes":8668,"sha256":"1f29e26e25b0627ba7c5242c198672695f5697be1a94444d8c254977bd8c1244","task":"t-049be3470362a7cf55d70ec84dc796dd","introduced":true},{"path":"test/support/seam_release_binding.dart","mode":"100644","blob":"fb79385ac88e380d66381cffcfbaf479f82e0184","bytes":4264,"sha256":"a320cbb0322a663f9c539629e7183e53983c59ffd5233cae047d1751b2f0ad42","task":"t-63d91d5b754230e9650a08e7d506da61","introduced":true},{"path":"test/support/seam_release_press.dart","mode":"100644","blob":"fcea70135aa8d865e814bb095d03a986105fa386","bytes":3922,"sha256":"db1794bb9e43ef4b9d479bb7c4f19fe9f92114f2d4d4c71feb57aa23f62dc1a0","task":"t-63d91d5b754230e9650a08e7d506da61","introduced":true},{"path":"test/support/seam_release_settings.dart","mode":"100644","blob":"ae9e88b08e7b0d8747b49ee5f572389105779978","bytes":4952,"sha256":"f289bfe6e4fe5176183cb899129b68a2c411731296556354d5cb192c5ff1b828","task":"t-63d91d5b754230e9650a08e7d506da61","introduced":true}],"manifestDigest":"3393c202dde156a4e489e711d031ebe7e1812cf74177c8c6fa1b895076b7c068"}}
seal: {"metadata":"728c7e31fdd530a34e9e82fe8e02a2da2de13ce1841be56b6e803399bd450742","structure":"2cb74dcf3cf747c3bdfbae7463e6aa06a8a9e7010a9777b246f9356d6b346122","Scenario":"ff09009d19e787c6a7e6a49e39afefb06af2a17d0e9189386568c48c71072c87","Acceptance":"bab0faa9b0f34e52a6060313aea054eab95d82e9bad050877f33ca1942ff12ad","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind limits, target and transition evidence

## Scenario

A workflow author can select the shipped settings or give the same keys to another module. Release and repair still work between stories.

## Acceptance

- Both settings tasks pass with the existing writer. Check ownership, approved helper changes, host behavior and Design#changes 1-3 and 6 against the plan.
- Review and finish this story at its own commit before publication code starts.

## Notes

None.
