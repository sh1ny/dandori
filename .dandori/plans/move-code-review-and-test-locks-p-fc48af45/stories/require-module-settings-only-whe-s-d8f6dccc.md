---
format: 3
id: "s-d8f6dccc23d1f6803f118559443b16d6"
kind: "story"
status: "open"
summary: "A module needs another owner for one check but should run unrelated commands without it."
parent: "p-fc48af457dd80ae8e80a065fa42f4231"
depends: []
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#imports","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#recheck","p-fc48af457dd80ae8e80a065fa42f4231#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:23Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T01:56:29Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"711860d81a275821d4b736e12e4db108a45e9736","red":"On the reviewed tree, binding had 19 failures, policy 4 and views 16. Missing active dependencies load, fail too late or report cycle errors. Callbacks can read undeclared inputs.","files":[{"path":"test/seam_module_binding_test.dart","mode":"100644","blob":"5fc7fa9d74703b1bdadd1081f4708484d438c919","bytes":7473,"sha256":"b6400eb5cf7bb69e284288c8ed63727c6706fdb4864d7e817fed2914ef017bde","task":"t-558d473cf69f293a34f81c3a3110c6b5","introduced":true},{"path":"test/seam_module_policy_test.dart","mode":"100644","blob":"eb4764fa2174aa7d53c2b4289ac40fc22d8f68aa","bytes":3842,"sha256":"b62a1b48f9eb43920778d4a975bbe69c1842d7fd049957544fecc7a658fa1fe0","task":"t-1c64e3e7ea6eb670d45500eb6712d3eb","introduced":true},{"path":"test/seam_module_views_test.dart","mode":"100644","blob":"321fd365da7dc68f02a65d9a835097a1a9e4a51b","bytes":10457,"sha256":"9e58cce2981ab4729527bcda4e81628db6ddd55e8a6e5f14555e170a5a9d77d2","task":"t-704b49ef3b4db4279f1863d89800c02a","introduced":true}],"manifestDigest":"5de23d224e0c5313c1b1e0ef4cd9048e054855876a00d29728b37026e3ea22e6"}}
seal: {"metadata":"b69bcb17e4501821bece9c61e42b3d6d4f4477d6bbd0e31d65815a28a3110ece","structure":"1a1f253a8b024089ab10558ccf8cc8c71f8ccb50a7093c8657a12dba5755b96b","Scenario":"42e1b1e92c2796e9ac3c1852dcc981f21aa9c979a7c552d870e4c171e230b80d","Acceptance":"496152fc6c5f02f62743bd9fc558d7db8fd6890b450340d4d79309906516dccf","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Require module settings only where used

## Scenario

A module needs another owner for one check but should run unrelated commands without it.

## Acceptance

- Resolve unconditional and active requirements against the selected set before providers, without reordering or selecting extra modules.
- Isolate callback settings by direct input, owner and enclosing path. Fail invalid access without partial results or writes.
- Keep independent default and cycles uses valid. Verify the integrated store, unchanged history, import budget and output on all three CI platforms.

## Notes

None.
