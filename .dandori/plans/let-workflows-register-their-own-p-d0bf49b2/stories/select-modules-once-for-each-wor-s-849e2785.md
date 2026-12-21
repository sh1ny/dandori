---
format: 3
id: "s-849e27852ef5ab24478c2f2c06f82a86"
kind: "story"
status: "open"
summary: "Select modules once for each workflow"
parent: "e-f6d0b9d8f6e0d905c55ffd43876d1a0f"
depends: []
design: ["p-d0bf49b2c86dc49aeb7b1bb87ff6be87#modules","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#context","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#decisions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#interactions","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#state","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#limits","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#verification","p-d0bf49b2c86dc49aeb7b1bb87ff6be87#coverage"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T21:08:56Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T22:39:38Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"f1209cce85392ae083b61a75d71ad90b62b526ac","red":"Selection and guard fail to load explicit modules. Binding, contract and editorial suites need the neutral module types, workflow extensions and compiler modules parameter.","files":[{"path":"test/seam_binding_test.dart","mode":"100644","blob":"db9948575b6fa4412cbd0b578205a0a374e0df27","bytes":3168,"sha256":"09c00734bf9e703ba80ea4798eb5bf830214fd5d074c1c94b8b0d27e947e4cdb","task":"t-18fdc814ed97385ef35772f008bfbba0","introduced":true},{"path":"test/seam_contract_test.dart","mode":"100644","blob":"77de9ba139a6571f09f7d708d56cf6fa8815c431","bytes":1345,"sha256":"9357c41d9e4fe7f2987d7e57b63f2756f893b42c3992fd9a38f60de2b4b14249","task":"t-b2cfb6618d8968b53b0ece4f41381030","introduced":true},{"path":"test/seam_editorial_test.dart","mode":"100644","blob":"7335608e174b61557697a251dcff5b7df5139c92","bytes":3194,"sha256":"669e8c75bd7a0e8fbfcd4eb897bd12727a9b262bac8168364552d679ed235d9c","task":"t-b2cfb6618d8968b53b0ece4f41381030","introduced":true},{"path":"test/seam_guard_test.dart","mode":"100644","blob":"bd5c0504493884b1848c43202232a22cf057e2ab","bytes":1505,"sha256":"ac0b8f3845c61f6178b2ede65b8f58350e4ff1c8ea3f16917ddaaea40341e515","task":"t-6af0ba7248ced416ecc1538a3aa16de8","introduced":true},{"path":"test/seam_selection_test.dart","mode":"100644","blob":"934542c950847697e3093ad7cf23ae36c5843d6c","bytes":2068,"sha256":"16c3011edc3d52419104984b0b125276364b004ff42351b8da7784647010b183","task":"t-4c32e7b7baba92e4c801873782a984a7","introduced":true},{"path":"test/support/seam_editorial.dart","mode":"100644","blob":"367fa0f01c15e3250663b5ae6eda6efe2032492f","bytes":4130,"sha256":"0ae3aff614c92854d024f748c418f460205f3c40afa3b11dde851186a3eb5b6d","task":"t-b2cfb6618d8968b53b0ece4f41381030","introduced":true},{"path":"test/support/seam_press.dart","mode":"100644","blob":"5133fa08718bf7eba4d7a38502c913e43587f132","bytes":949,"sha256":"c5c17336b4f71d2b30617df525f565d535caf79c5f2bd7c67e1980d0fefdb425","task":"t-b2cfb6618d8968b53b0ece4f41381030","introduced":true}],"manifestDigest":"de3765e0e2de4965cae5e88205d667cba4fb520e558a0023c6175ca9eefa7b35"}}
seal: {"metadata":"72041bd24151d0515bf57ee3c970177d7bbd0fdefffc11cb73c284e072e2cab8","structure":"a6ca74fdefbee6d3f810b04b23a8202a23bb9969f16439c4a01db0de31c72793","Scenario":"69a05727790078470646164b079b707f5c40bb4a9f447a99149df5135fd0f83b","Acceptance":"0d33475e691cd5d3969f85cc060919f4c3196a237ce587e4b6b9dc8d0c8d557c","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Select modules once for each workflow

## Scenario

An embedding host needs two simultaneous workflows with different rule names and settings.

## Acceptance

- Explicit selection isolates both runners. The v1 host preserves omitted bindings and refuses untrusted or ambiguous configuration.
- Unknown and repeated IDs or an attempted selection patch fail before provider calls. An empty selection accepts only core names.
- The editorial desk setting survives a valid patch. Wrong types, extra keys, duplicate owners and missing references give located failures.
- Interleaved runners can reuse a name without leaking settings. A selected name cannot be shadowed. An unselected name can be reused.
- The same custom check works after copies and in graph replay. Setup rejects invalid local declarations without starting a provider.
- Changing selection or a patch while the prompt is open refuses publication and leaves the history unchanged.

## Notes

None.
