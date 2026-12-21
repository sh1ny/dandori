---
format: 3
id: "s-1de29d40307b0760514e5ab36631f158"
kind: "story"
status: "open"
summary: "A person wants readable filenames while every client continues to select records by stable ID."
parent: "e-3eb40b0390ee73edbb7982aab97722e0"
depends: []
design: ["p-fe7e20e0669b9b57f964ee0507805ac3#context","p-fe7e20e0669b9b57f964ee0507805ac3#decisions","p-fe7e20e0669b9b57f964ee0507805ac3#modules","p-fe7e20e0669b9b57f964ee0507805ac3#interactions","p-fe7e20e0669b9b57f964ee0507805ac3#state","p-fe7e20e0669b9b57f964ee0507805ac3#limits","p-fe7e20e0669b9b57f964ee0507805ac3#verification","p-fe7e20e0669b9b57f964ee0507805ac3#history"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:06:21Z"}
  - {"action":"lock-tests","to":"open","person":"sh1ny","agent":"GPT-6.3 Astra","channel":"cli","at":"2026-12-21T14:18:56Z","report":{"policy":{"format":"story-v3","directory":"test","marker":"@Tags(['pending'])","maxFiles":128,"maxFileBytes":2097152,"maxTotalBytes":16777216},"commit":"85466a60e64623706add3ea66ea3875a7db86ab7","red":"Each mise run test -- <file> exited 1 on Windows. test/readable_names_test.dart: 1 failed (missing readable root); test/readable_lookup_test.dart: 2 failed (readable folder rejected and placement not resolved); test/readable_paths_test.dart: 2 failed (Windows excess create accepted and long slug missing); test/readable_children_test.dart: 2 failed (nested parent not found and readable repair refused; legacy repair passes)","files":[{"path":"test/readable_children_test.dart","mode":"100644","blob":"d4ecd82edecb68d2c47d7cef7871c5924fe08315","bytes":2152,"sha256":"c91114b56d4602c90a79c290cd96049f7203ae50a08e37dfaaee98bef239a4b1","task":"t-a71219968d348463f535bb30bf133933","introduced":true},{"path":"test/readable_lookup_test.dart","mode":"100644","blob":"71f174f7a7a034d25b0c23254e5bae02f6ec8cf0","bytes":1558,"sha256":"b04cdc310f030b31003379a9ba14fa1b36a10c16236d873a9413cdecb5600ab0","task":"t-29046d835cea454a6e1f15bb4f43b9ac","introduced":true},{"path":"test/readable_names_test.dart","mode":"100644","blob":"bbaa59c6a0081fcbd2f491de46218e53d94edd58","bytes":1628,"sha256":"3a9357da16b2c812936e5ae5d6ed0ee27cf075443fe860a1bc6584c0fb92569b","task":"t-3976fa647131425326fdb8ad0975fcfc","introduced":true},{"path":"test/readable_paths_test.dart","mode":"100644","blob":"665ac7f57c06364eab8f56cf780f532a4bbfbafb","bytes":1555,"sha256":"ee46cefd767ffc43be92257524f9af8ecce2fe8069622fec8b3a7862627209be","task":"t-2115a1895df79fb01c16d8736a05a2aa","introduced":true},{"path":"test/support/readable_store.dart","mode":"100644","blob":"4174cc4e00ae0dced1d0750c35b17159a48a0765","bytes":4143,"sha256":"e836676de99adc741dfc2c15bbaf1aa26fa3ea62a2b070c87179f2602c1f431d","task":"t-3976fa647131425326fdb8ad0975fcfc","introduced":true}],"manifestDigest":"541f37012b7ed7f040bba534deba632c6818012057a6bc8efd956589c8c43d5b"}}
seal: {"metadata":"c3f53c595f3df0d74ea2d1c931dcefa584c15664def1803f4a8113ba2ebc8dde","structure":"8ff811e34d10aa0d8fbd499e236f86defb4090f6e35cd2b24f7c7a5f294779b5","Scenario":"2ecabbd0da54f28c883aa7b84aaa44a3d9e275ccb63e20aaff602729f4ba4b1d","Acceptance":"b444de0e7eb080d2cc7178d07f71c00513f917f7abf10ee24d52ae095eafe9f8","Notes":"8847a8f885024040a47d3abd6e2408784ed844e8d0c714bf3fd816ab26c3d491"}
---
# Place and reopen records by full identity

## Scenario

A person wants readable filenames while every client continues to select records by stable ID.

## Acceptance

- Allocate safe, frozen names and reject conflicting identities.
- Create and repair children in their actual root layout without changing locked tests.

## Notes

Group 1 of four. Keep workflow policy in data. Finish with independent code review and checkout evidence.
