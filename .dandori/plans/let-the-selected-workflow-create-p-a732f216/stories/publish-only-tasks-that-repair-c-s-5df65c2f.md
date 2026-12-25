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
seal: {"metadata":"762a42c3132c2c7708516147d18003db2901191cd33dfd2bdb1a5ca882f1b3ac","structure":"8846ecc8a84ba2416f159c724a8f51dbd9db98abdc952788017f643026956939","Scenario":"f0e0b6deb288decc0461505d074b24fcc90040f0a555b64f5db7b0ca8cb1238b","Acceptance":"1b519dfb97a64299f76c09fb46efa33e7561c9412ca67420ba0bde92e36f1941","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Publish only tasks that repair can reproduce

## Scenario

Start code only after the settings story is reviewed and finished. A writer can stop after the parent and another can still finish the same batch.

## Acceptance

- Both publication tasks pass. Check the golden rule, unchanged policy bytes, locked grants, ordered output and plan acceptance by hand as in Design#verification.
- Report frozen replay comparisons, both directions of interrupted-store compatibility, integrated CLI check, CI on all three systems and size against Design#limits before merge.

## Notes

None.
