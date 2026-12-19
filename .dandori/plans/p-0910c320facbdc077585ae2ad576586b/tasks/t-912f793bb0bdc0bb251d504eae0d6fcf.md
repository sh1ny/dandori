---
format: 1
id: "t-912f793bb0bdc0bb251d504eae0d6fcf"
kind: "task"
status: "open"
summary: "Append materializes optional lists, scalar set is typed and last wins, remove selects a single ID. Ordered remove and reappend can change a gate list."
parent: "s-8b42685f623e112f6d5104283b87b266"
depends: ["t-ff7967c248a1707d020314e9efe416fa"]
design: ["p-0910c320facbdc077585ae2ad576586b#patches","p-0910c320facbdc077585ae2ad576586b#loading","p-0910c320facbdc077585ae2ad576586b#schema"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T09:23:00Z"}
seal: {"metadata":"80ca48c464a2d85485ce2d2ce4550239fedd1fbf2a8ccd0615be05e685cea3d5","structure":"40f443f720e609a9bbfb23a7f09825a21c8c8ce66f31f44bb50ea6380feeb0a5","Work":"38788078d2985adf3d96d6b259cf1bfbdf46692d3735f645c6d15dff3c57be52","Acceptance":"8d706940523aac612ba83bca4fb129e7a862bb8d28316399769f8dfee13a98e9","Notes":"e0ad9d68f9d203cc3078ddc4000493f0dc0d3d017485d75aa5ee141f80f48615"}
---
# Apply ordered ID patches without mutating the base

## Work

Apply project replacement or patch then repeated named CLI layers. Validate operations immediately and resolve references on the final result. Advice 1.5: replace the enclosing ID member by remove then append to change scalar lists or add absent optional scalars.

## Acceptance

- Append materializes optional lists, scalar set is typed and last wins, remove selects a single ID. Ordered remove and reappend can change a gate list.
- Reject stale, duplicate, malformed and ambiguous targets, identity changes, bad final references and illegal scalar-list indexing with layer and operation. Failure leaves the base intact.
- Keep the engine independent of default kind, command and section names; use only declared workflow rules.

## Notes

Astra owns the locked tests in `test/workflow_patches_test.dart` and their fixtures. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
