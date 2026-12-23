---
format: 3
id: "s-d71964872f140933aed29143750f4df3"
kind: "story"
status: "open"
summary: "An editorial workflow needs a creator-only write and a separate read label without inheriting the default role names."
parent: "p-fc48af457dd80ae8e80a065fa42f4231"
depends: []
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#imports","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#recheck","p-fc48af457dd80ae8e80a065fa42f4231#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:21Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T01:56:26Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"711860d81a275821d4b736e12e4db108a45e9736","red":"On the reviewed tree, binding had 7 failures, identity 17 and guidance 8. Core still supplies legacy authority and allows role patches. Declared identity mappings fail to load for writes, replay and guidance.","files":[{"path":"test/seam_role_binding_test.dart","mode":"100644","blob":"0d4227c018173918c55037eb5bf3171da7b933da","bytes":7921,"sha256":"8bbad67dd4efbf2b9f728991a96267f27238b7e9c1e9a680b45dd5611ba0255d","task":"t-52172b3d79077f6b0d52898d6d33d3a6","introduced":true},{"path":"test/seam_role_guidance_test.dart","mode":"100644","blob":"8cd47155aaa4cc9c118b26d7049db374491d2b3f","bytes":7302,"sha256":"122cf489a02a5390363fe80670f58103f1e2ad71da59a76371f1585d143631e3","task":"t-c1bee6565e01daedd6eda2ead5533ba0","introduced":true},{"path":"test/seam_role_identity_test.dart","mode":"100644","blob":"796fdf0b98bb8d21f00dfb613f5f3ae5910d1137","bytes":7784,"sha256":"1710a45698e7bd754ef42b9b3cf72f4545e796e0d47ea6c4441f077d9358b494","task":"t-db232d5363a156fd0685002a10c04cb5","introduced":true},{"path":"test/support/seam_contract_types.dart","mode":"100644","blob":"b99c1237f22d4db8ca395ec15249081a124bf9bb","bytes":3383,"sha256":"3d8199d175480ad057b2edcc82152c2a4a5929ab445f9d9b3acccf9d8bdd43d5","task":"t-52172b3d79077f6b0d52898d6d33d3a6","introduced":true},{"path":"test/support/seam_role_output.dart","mode":"100644","blob":"289f56ce66a6bc4bbab64edabc93498ea3721b98","bytes":3621,"sha256":"f20be4ae72673130370ca53712ec6c8c76edb4c8c8f5652abcaeda871c1f18cc","task":"t-c1bee6565e01daedd6eda2ead5533ba0","introduced":true},{"path":"test/support/seam_roles_4940054.json","mode":"100644","blob":"25601f9f8dcf68632b560cb8015fe95ee1feefc6","bytes":13559,"sha256":"c12297ed43b15ae2ab3820490db4abb08d7a52fa273e50b1c202a0957b0655e6","task":"t-c1bee6565e01daedd6eda2ead5533ba0","introduced":true}],"manifestDigest":"cbb0e4c48394bf98ec8ae88d613e1b4045d9ab8e63f1c0c44f2a0fdc10f505c0"}}
seal: {"metadata":"2fdc4e778c80e508e3aac60fd07747c4394d82623f4b7b66636dd3da3d302eed","structure":"22ec0215c6e6dc65247e13d90469cdd514c80bcfeec48171c3298ea1a30930b7","Scenario":"a9a69d9c1a8fb1229ecae3820855a8cfefb0b19f3e6c745b3262dd0fa1e22d6a","Acceptance":"a4e7c6a8acbd1c0f96ab09e2339e0ec0f2828b670c03d0401379588352a2b48a","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind workflow roles to identity rules

## Scenario

An editorial workflow needs a creator-only write and a separate read label without inheriting the default role names.

## Acceptance

- Compile the six identities and retain legacy Dart and v1 behavior without core policy names.
- Live writes and history enforce the same authority, including approval drift and inherited actors.
- Hints and structured outputs agree with the selected action. Preserve default wire order, digests and the import ceiling.

## Notes

None.
