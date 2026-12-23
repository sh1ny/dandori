---
format: 3
id: "s-d71964872f140933aed29143750f4df3"
kind: "story"
status: "open"
summary: "An editorial workflow needs a creator-only write and a separate read label without inheriting the default role names."
parent: "p-fc48af457dd80ae8e80a065fa42f4231"
depends: []
design: ["p-fc48af457dd80ae8e80a065fa42f4231#context","p-fc48af457dd80ae8e80a065fa42f4231#decisions","p-fc48af457dd80ae8e80a065fa42f4231#modules","p-fc48af457dd80ae8e80a065fa42f4231#interactions","p-fc48af457dd80ae8e80a065fa42f4231#state","p-fc48af457dd80ae8e80a065fa42f4231#imports","p-fc48af457dd80ae8e80a065fa42f4231#limits","p-fc48af457dd80ae8e80a065fa42f4231#recheck","p-fc48af457dd80ae8e80a065fa42f4231#verification"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-23T00:58:21Z"}
seal: {"metadata":"aa3f3c1705834d595abfe2ba966631947e03f8ef6d54b2a3e0aa04241d72df91","structure":"22ec0215c6e6dc65247e13d90469cdd514c80bcfeec48171c3298ea1a30930b7","Scenario":"a9a69d9c1a8fb1229ecae3820855a8cfefb0b19f3e6c745b3262dd0fa1e22d6a","Acceptance":"a4e7c6a8acbd1c0f96ab09e2339e0ec0f2828b670c03d0401379588352a2b48a","Notes":"103c3974fb07c5abae7460edae6f5972b375e0d910e36fe1067a2de5915cac5d"}
---
# Bind workflow roles to identity rules

## Scenario

An editorial workflow needs a creator-only write and a separate read label without inheriting the default role names.

## Acceptance

- Compile the six identities and retain legacy Dart and v1 behavior without core policy names.
- Live writes and history enforce the same authority, including approval drift and inherited actors.
- Hints and structured outputs agree with the selected action. Preserve default wire order, digests and the import ceiling.

## Notes

None.
