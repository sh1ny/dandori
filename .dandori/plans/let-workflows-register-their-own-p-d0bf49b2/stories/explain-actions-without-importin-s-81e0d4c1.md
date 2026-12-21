---
format: 3
id: "s-81e0d4c17d4d15335a1025d8e6d7544a"
kind: "story"
status: "open"
summary: "Explain actions without importing default policy"
parent: "e-f6d0b9d8f6e0d905c55ffd43876d1a0f"
depends: []
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#guidance","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:09:33Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T22:39:58Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"f1209cce85392ae083b61a75d71ad90b62b526ac","red":"Prime adds seek_independent_review on an unbound profile. The import guard finds three forbidden host paths and no ModuleTarget export. Guidance cannot load the public module types.","files":[{"path":"test/seam_guidance_test.dart","mode":"100644","blob":"36f2eafbc2a7138fb017dd551b11a3a08c64d612","bytes":7193,"sha256":"56245ff552736b2e583a1dd803456e6e18bf37bb21d63260533b1909b961e279","task":"t-cf80709fdabfeadf014debda9c5dae62","introduced":true},{"path":"test/seam_import_test.dart","mode":"100644","blob":"d9537b84e620ea5c4d5f9f72804e77eb846033a9","bytes":8504,"sha256":"282b5e22fa4aaa98923c22616354319e7d80710fc99702eb872462f25129c2c9","task":"t-f08d348d1ebdae6c67ac38fdafe73b0b","introduced":true},{"path":"test/seam_output_test.dart","mode":"100644","blob":"fcfd56c5f3c65bf5f4baa42944d9bebdbd591730","bytes":2353,"sha256":"a184ef6a07562d0ad8c5043672fd52837901e10233238a501ac93269563bf56e","task":"t-ae6e49dcae72662ecd83656bf071756d","introduced":true},{"path":"test/support/seam_6915c8f.json","mode":"100644","blob":"3df8d451dc9c8f9d3e299835f23a9fda21be5d87","bytes":5050,"sha256":"e51f2c6decc8331cc733acf612177c65ef7a8269829df12ac25295eb92926edc","task":"t-ae6e49dcae72662ecd83656bf071756d","introduced":true},{"path":"test/support/seam_output.dart","mode":"100644","blob":"cd7a556cd49cc5d00e3b526e24744ff7b6e1c180","bytes":2182,"sha256":"81908cc8ee6d9339462cc9953ce43c32f8c79a85b3fed97adf63660f245d5c3b","task":"t-ae6e49dcae72662ecd83656bf071756d","introduced":true}],"manifestDigest":"adbef0baf082bc0a0a92850941a0121a3b08879dd32c75661b3e290f57d6a8a4"}}
seal: {"metadata":"68f84b369886614982e0aa44d262f05230fcb150bc3adde79703e3a4c5a3e9d7","structure":"de296afa28b1c9b0980fe22ba997e5b622a7453fa9c6ff778a8bffe73cf3dcbd","Scenario":"43234bb52665aa41cc137f7205fa473fbc5afa1f8269af3e5f5e9e658f1b104e","Acceptance":"ecf465b922532e5c0c938cbb968849f32308997931e07f5e9d192f86cda029be","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Explain actions without importing default policy

## Scenario

An editor needs desk guidance rather than reviewer instructions. Default agents still need their existing fields.

## Acceptance

- Both workflows get their own guidance. The dependency check bars direct and transitive paths to the default implementation.
- Collisions fail without live items. A failing hook produces no partial briefing and cannot overwrite a command or actor.
- A ready editorial child shows the desk on both reads without risk data. Default field order and omission match the integrated baseline.
- A waiting editorial parent has custom fields and no review hints. Default reviewer options, rounds, blockers and CI fields keep their positions and values.
- Independent review occurs once only when required. An editor gets the registered label. Session output excludes arbitrary descriptions and respects the byte cap.
- Every execution root resolves and none can reach host or shipped module code, including indirectly. Compatibility callers still load their v1 workflows.
- The public fixture works without internal imports. Capture the integrated and candidate SHAs and zero differences. Run check and report the three-platform CI results.

## Notes

None.
