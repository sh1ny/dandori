---
format: 3
id: "s-6c95912bbe153b84d7409fe3053c3367"
kind: "story"
status: "open"
summary: "A person scans selected records while scripts consume exactly the same bytes."
parent: "e-3eb40b0390ee73edbb7982aab97722e0"
depends: []
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#table"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:59Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:19:19Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"85466a60e64623706add3ea66ea3875a7db86ab7","red":"Each mise run test -- <file> exited 1 on Windows. test/readable_table_test.dart: 3 failed (header absent, unsafe controls and invalid row offset); test/readable_wire_test.dart: 2 failed (exact JSON checks passed but empty and pending tables lack headers)","files":[{"path":"test/readable_table_test.dart","mode":"100644","blob":"cf751b526fcda831e6c15acdd9fda77eb3d9730b","bytes":2169,"sha256":"e315d3711c46d6c441f31c2f90daeabf90b843d7fad5b5fd1047072726bc0553","task":"t-add6f8275ebd2223d55f749e24b1effb","introduced":true},{"path":"test/readable_wire_test.dart","mode":"100644","blob":"ef9bb48a2a0c50d683552788114447cee65785db","bytes":2711,"sha256":"9f65cf1517112fd092a284b707bdd220452f4580178378433e3888b4b32d1131","task":"t-e15816892d085f8962a24254c714c1bd","introduced":true}],"manifestDigest":"e9b76d0e6243bbd129fad2dac7714460072d53ccd6a848ca7400123bc5ff0b82"}}
seal: {"metadata":"080b707a06b23ede0198a4b8e23779b76957ebc3ac0bac4126a4defe53b28f77","structure":"a389ea118487616e621853e982494ed9295713341088289a0364d46824839207","Scenario":"0d1db6e4a9dfc666118b4906a72138d6eb4b8400d11e7e2f2494625e4a2ef8ce","Acceptance":"b81170c6b47cfc8996bbd9f17e16830d538b106b7b0904b16382c2c9d8dd10a2","Notes":"cf3be7a129366d264fdeedd699b8efdd569539fae5ccbcef2e72216bef09371d"}
---
# Read a table without breaking list clients

## Scenario

A person scans selected records while scripts consume exactly the same bytes.

## Acceptance

- Keep filtered rows aligned, safe and complete even with invalid work.
- Keep JSON byte-identical across successful and failing snapshots.

## Notes

Group 3 of four. Keep workflow policy in data. Finish with independent code review and checkout evidence.
