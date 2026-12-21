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
seal: {"metadata":"489ea7897c92be4b55711b3e462ca8b5c9aa4237408bed9c74b10cc7bb64d836","structure":"de296afa28b1c9b0980fe22ba997e5b622a7453fa9c6ff778a8bffe73cf3dcbd","Scenario":"43234bb52665aa41cc137f7205fa473fbc5afa1f8269af3e5f5e9e658f1b104e","Acceptance":"ecf465b922532e5c0c938cbb968849f32308997931e07f5e9d192f86cda029be","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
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
