---
format: 1
id: "s-896c77be365303d72a0a610359e5ec60"
kind: "story"
status: "done"
summary: "Install and discover the selected workflow skills"
parent: "e-654068eb178b6ad957b778776c3a963a"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#skills","p-300f69905e03abb1b3a1723dcb95bbdf#setup"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:44Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:05:47Z","reason":"Opus passed story s-896c77be at 2e7c7fb in round 2; CI run https://github.com/sh1ny/dandori/actions/runs/50495477986 passed on ubuntu, macOS, and Windows."}
seal: {"metadata":"46807ed18b53c8e25d5b1c64bce826464bee34ab864a933097fed690eea5ee1d","structure":"234204c56e8f220228a4850e4e3e33ad52cd4409018f8e85c8179d75a4223d95","Scenario":"cf676c3171f4afde7bd1131d41a34257cf4c5e16db9d50e2ee1b3311d10dd59c","Acceptance":"2c81b4859e1bbc216e24f5e2e76660d31728658171177aab6da2f6accd012e0f","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Install and discover the selected workflow skills

## Scenario

A host changes a skill by patch and installs it for four agents without overwriting local work.

## Acceptance

- Offline package and native resources agree. Discovery names the correct pins. Explicit setup supports upgrades and recovery across shared roots.

## Notes

None.
