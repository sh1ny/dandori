---
format: 1
id: "s-87d4308bdbcab2748d1555673ae72061"
kind: "story"
status: "done"
summary: "Accept a specific decision through an allowed channel"
parent: "e-654068eb178b6ad957b778776c3a963a"
depends: []
design: ["p-300f69905e03abb1b3a1723dcb95bbdf#approval","p-300f69905e03abb1b3a1723dcb95bbdf#ci"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"cli","at":"2026-12-19T12:15:46Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-19T14:51:04Z","reason":"Opus passed story s-87d4308b at 4552a23; should-fix items and owner v1 accept channel ruling landed in 9d8a8a1 with CI run 50500960086 green on all three platforms."}
seal: {"metadata":"83616e893169b56147a83997b76903239ed157be43f80dc4d1de4b72d913557f","structure":"feabdc20fc494c16e56d400988ecadf90a3e451265d05e43af1f21d5bb83bdf9","Scenario":"3f85073c3ee63068f568215d1f0931ec4bad4c2a6e1075d0c932870a51ffc34c","Acceptance":"9cef638e2c4d17c9df0cd5874bcd6853fd9b373171f011e419e7826ab688c5ae","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Accept a specific decision through an allowed channel

## Scenario

A maintainer approves by terminal or explicitly granted provider. Another project commissions a volume through its own transition.

## Acceptance

- Wrong subjects and stale answers leave history untouched. The recorded channel and protected receipt replay offline.
- The patched native publishing cycle completes on all three platforms.

## Notes

None.
