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
seal: {"metadata":"2d19ce9d08c617105ff8e71505ac2693312ead94533dc5cfd6c5875978119802","structure":"1a1f253a8b024089ab10558ccf8cc8c71f8ccb50a7093c8657a12dba5755b96b","Scenario":"42e1b1e92c2796e9ac3c1852dcc981f21aa9c979a7c552d870e4c171e230b80d","Acceptance":"496152fc6c5f02f62743bd9fc558d7db8fd6890b450340d4d79309906516dccf","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
