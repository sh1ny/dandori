---
format: 3
id: "s-4a22569fc4609a62477f5974486a4af0"
kind: "story"
status: "open"
summary: "Bind limits, target and transition evidence"
parent: "e-88f0dc28d6ffc880837c03e9ef86ff08"
depends: []
design: ["p-a732f2166ec53a5d400c230b04f2ad39#context","p-a732f2166ec53a5d400c230b04f2ad39#decisions","p-a732f2166ec53a5d400c230b04f2ad39#modules","p-a732f2166ec53a5d400c230b04f2ad39#interactions","p-a732f2166ec53a5d400c230b04f2ad39#state","p-a732f2166ec53a5d400c230b04f2ad39#changes","p-a732f2166ec53a5d400c230b04f2ad39#locks","p-a732f2166ec53a5d400c230b04f2ad39#limits","p-a732f2166ec53a5d400c230b04f2ad39#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-25T14:07:38Z"}
seal: {"metadata":"6c29dbd3923d45262279e1c2b2a12a9eacf1a2462ab9c06d3e3c7bfd418ab7b0","structure":"2cb74dcf3cf747c3bdfbae7463e6aa06a8a9e7010a9777b246f9356d6b346122","Scenario":"ff09009d19e787c6a7e6a49e39afefb06af2a17d0e9189386568c48c71072c87","Acceptance":"bab0faa9b0f34e52a6060313aea054eab95d82e9bad050877f33ca1942ff12ad","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind limits, target and transition evidence

## Scenario

A workflow author can select the shipped settings or give the same keys to another module. Release and repair still work between stories.

## Acceptance

- Both settings tasks pass with the existing writer. Check ownership, approved helper changes, host behavior and Design#changes 1-3 and 6 against the plan.
- Review and finish this story at its own commit before publication code starts.

## Notes

None.
