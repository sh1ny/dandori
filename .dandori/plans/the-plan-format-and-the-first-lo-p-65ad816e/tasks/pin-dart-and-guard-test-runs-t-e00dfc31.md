---
format: 1
id: "t-e00dfc3159514db6b404ea4a63db8a75"
kind: "task"
status: "done"
summary: "Make mise the entry point for project commands and keep full test runs on CI."
parent: "s-7f46506c923f4d46b9f5a82a06621653"
depends: []
design: ["p-65ad816e95fc4c97b4ab0269df528f39#development","p-65ad816e95fc4c97b4ab0269df528f39#tests"]
history:
  - {"action":"create","to":"open","person":"sh1ny","agent":"Astra","channel":"bootstrap","at":"2026-12-18T15:14:21Z"}
  - {"action":"start","to":"active","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:38:12Z"}
  - {"action":"finish","to":"done","person":"sh1ny","agent":"Gemini 4 Neon","channel":"cli","at":"2026-12-18T17:38:23Z","reason":"Implemented in commits 1f18752 and 2cb96c7 and merged in PR #1 (f4b195a); CI run 50346634551 passed on Linux, Windows, and macOS."}
seal: {"metadata":"8c33535c9363b0af5cdaded4b7e436aaa46f9200f9e642011dab3d3ae2de4c93","structure":"e4be10672fa1c979c3d37227c8ca6fac0df0fcbfb488f4528dc959b324fabf12","Work":"0518c2d09827ba412170a2c7e151784e76d65833bb5eaf1ed22074f7300275dd","Acceptance":"e914d4420a833784beca56eff19637435f8851452d91b5af565779b96cffda43","Notes":"68203d86c6b76fa0635634b32d58a32c599dd7b2b7db363e9f436835cdf20346"}
---
# Pin Dart and guard test runs

## Work

Commit mise.toml with Dart 3.14.3 and setup, skills, cli, analyze, format, test and test-all. Setup resolves dependencies and calls skills. Add `.dandori/** text eol=lf` to .gitattributes. Run setup, analysis, format checks and test-all in GitHub Actions on Windows, macOS and Linux. Use tool/test_target.dart to validate arguments before spawning Dart. Do not retry failed tests. The next task supplies the installer.

## Acceptance

- The test task accepts one Dart test file, --name with a filter, or --tags with a tag. It refuses an empty target, directories and combinations before starting the runner.
- Only test-all with CI=true can request an unfiltered run. The guard returns an argument list without shell interpolation.
- The three CI jobs exercise the pinned SDK and tasks. A Git checkout keeps record newlines as LF.

## Notes

Astra owns the locked tests in `test/toolchain_test.dart`. The implementer must not change them. Raise disputes with evidence for Astra and the owner to decide.
