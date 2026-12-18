---
format: 1
id: "t-a5664d45ded148609c3b7fc3489fad61"
kind: "task"
status: "done"
summary: "Add child items after acceptance and enforce the editing rights of authors, owners and assignees."
parent: "s-a87aa31cb3d04924adfed90a4627f3ca"
depends: ["t-cec962e3b135425a95eba34f9f1d98bc"]
design: ["p-65ad816e95fc4c97b4ab0269df528f39#records","p-65ad816e95fc4c97b4ab0269df528f39#states","p-65ad816e95fc4c97b4ab0269df528f39#evidence","p-65ad816e95fc4c97b4ab0269df528f39#commands","p-65ad816e95fc4c97b4ab0269df528f39#discovery"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Work"}
  - {"action":"edit","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:42:29Z","section":"Acceptance"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:14Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:41:16Z","reason":"Implemented in commits aeec963 and c3ed780 and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"72d2545d79300b261e6efc5bb1e2edc4b35a43158d7c038e6f76a332459bc95f","structure":"0e8865e22623cc00f740be14216ed5c63f5aab9871ce80f2b052748ef2abc98e","Work":"610760646c1b1f6f4dee4cefe57f4b3a1dac3363224f252bbb2dc9b28a0d2e78","Acceptance":"a1c8c879e9856fd4165b7e0dae9ed5bc42e455eb5329826af951acf6973f3bfd","Notes":"f108b7f5ab2a09d9b7373a18b824ce9ac6358e4504cd3b3ff6d10f48faaf0c06"}
---
# Create and edit linked work

## Work

Implement work creation and replacement. Resolve parent, design and dependency prefixes before storing links. An owner's agent can edit open content as its original author. The owner-only route requires agent null under the accepted states rule.

Use the parent `KindSpec` to decide which children it can own. Resolve the description and permitted sections through `SectionSpec` and `EditRule`. Keep the authority checks in the engine.

## Acceptance

- Create each work kind at legal depths. Refuse an unaccepted or closed parent and invalid links. Persist full IDs and honor the default assignee.
- An open description or criterion can be replaced by its author or the owner directly. Freeze it on start or block. Only the assignee or their agent can edit live Notes.
- Edits preserve status and identify the changed section. Closed items refuse edits.
- The engine reads allowed children, section names and edit permissions from the workflow for each kind. Creation and replacement do not duplicate those rules in the CLI.

## Notes

Astra owns the locked tests in `test/children_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
