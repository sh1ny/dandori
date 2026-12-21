@Timeout(Duration(minutes: 5))
library;

import 'package:dandori/src/store_layout.dart';
import 'package:test/test.dart';

void main() {
  group('PathBudget', () {
    test('Windows file limit 259 passes at boundary and fails one unit over', () {
      final budget = PathBudget.forPlatform(isWindows: true);
      // Relative path: .dandori\plans\a-p-12345678\a-p-12345678.md
      // Segments: 8 + 1 + 5 + 1 + 12 + 1 + 15 = 43; with separator after prefix = 44.
      // Temp file: .dandori\plans\a-p-12345678\.dandori-tmp-0000000000000000.tmp
      // Temp relative length: 8 + 1 + 5 + 1 + 12 + 1 + 33 = 61; with sep = 62.
      // Use a long stem so the file itself (46 chars) is longer than the temp file (33 chars).
      final stem = '${'a' * 32}-p-12345678'; // 43 chars
      final segments = ['.dandori', 'plans', stem, '$stem.md'];
      // Relative with leading separator: \ + 8 + \ + 5 + \ + 43 + \ + 46 = 106.
      final exactPrefix = 'C:\\${'x' * (259 - 106 - 3)}';
      expect(budget.join(exactPrefix, segments).length, 259);
      expect(budget.checkFile(exactPrefix, segments), isEmpty);

      final overPrefix = '${exactPrefix}z';
      expect(budget.join(overPrefix, segments).length, 260);
      final diagnostics = budget.checkFile(overPrefix, segments);
      expect(diagnostics, isNotEmpty);
      expect(
        diagnostics.any(
          (d) =>
              d.rule == 'store.path_too_long' &&
              d.location == budget.join(overPrefix, segments),
        ),
        isTrue,
      );
    });

    test('Windows counts UTF-16 code units including surrogate pairs', () {
      final budget = PathBudget.forPlatform(isWindows: true);
      final stem = '${'b' * 32}-p-12345678'; // 43 chars
      final segments = ['.dandori', 'plans', stem, '$stem.md'];
      // Surrogate pair '😀' is 2 UTF-16 code units (4 UTF-8 bytes).
      // 'C:\😀' has length 5. Relative with leading sep is 106.
      final exactPrefix = 'C:\\😀${'a' * (259 - 106 - 5)}';
      expect(budget.join(exactPrefix, segments).length, 259);
      expect(budget.checkFile(exactPrefix, segments), isEmpty);

      // Replacing one BMP 'a' (1 unit) with '😀' (2 units) pushes it to 260.
      final overPrefix = 'C:\\😀😀${'a' * (259 - 106 - 6)}';
      expect(budget.join(overPrefix, segments).length, 260);
      final diagnostics = budget.checkFile(overPrefix, segments);
      expect(diagnostics.any((d) => d.rule == 'store.path_too_long'), isTrue);
    });

    test(
      'Windows directory limit 247 passes at boundary and fails one unit over',
      () {
        final budget = PathBudget.forPlatform(isWindows: true);
        final stem = '${'d' * 32}-p-12345678'; // 43 chars
        final dirSegments = ['.dandori', 'plans', '$stagingDirPrefix$stem'];
        // Relative with leading sep: \ + 8 + \ + 5 + \ + 51 = 67.
        final exactPrefix = 'C:\\${'p' * (247 - 67 - 3)}';
        expect(budget.join(exactPrefix, dirSegments).length, 247);
        expect(budget.checkDirectory(exactPrefix, dirSegments), isEmpty);

        final overPrefix = '${exactPrefix}q';
        expect(budget.join(overPrefix, dirSegments).length, 248);
        final diagnostics = budget.checkDirectory(overPrefix, dirSegments);
        expect(
          diagnostics.any(
            (d) =>
                d.rule == 'store.path_too_long' &&
                d.location == budget.join(overPrefix, dirSegments),
          ),
          isTrue,
        );
      },
    );

    test('Windows temp file name counts toward 259 file limit', () {
      final budget = PathBudget.forPlatform(isWindows: true);
      // Short filename 'plan.md' (7 chars) vs sample temp name (33 chars).
      final segments = ['.dandori', 'plans', 'a-p-12345678', 'plan.md'];
      final tempSegments = [
        '.dandori',
        'plans',
        'a-p-12345678',
        sampleTempFileName,
      ];
      // Temp relative with leading sep: \ + 8 + \ + 5 + \ + 12 + \ + 33 = 62.
      final exactPrefix = 'C:\\${'t' * (259 - 62 - 3)}';
      expect(budget.join(exactPrefix, tempSegments).length, 259);
      expect(budget.checkFile(exactPrefix, segments), isEmpty);

      final overPrefix = '${exactPrefix}u';
      expect(budget.join(overPrefix, tempSegments).length, 260);
      final diagnostics = budget.checkFile(overPrefix, segments);
      expect(
        diagnostics.any(
          (d) =>
              d.rule == 'store.path_too_long' &&
              d.location == budget.join(overPrefix, tempSegments),
        ),
        isTrue,
      );
    });

    test('POSIX enforces 255-byte UTF-8 component cap on Linux and macOS', () {
      for (final isMacOS in [false, true]) {
        final budget = PathBudget.forPlatform(
          isWindows: false,
          isMacOS: isMacOS,
        );
        // 'é' is 2 UTF-8 bytes and 1 UTF-16 code unit.
        // 127 * 2 + 1 = 255 bytes -> passes.
        final atLimit = '${'é' * 127}a';
        expect(budget.checkDirectory('/repo', ['.dandori', atLimit]), isEmpty);

        // 128 * 2 = 256 bytes (only 128 UTF-16 units) -> fails.
        final overLimit = 'é' * 128;
        final diagnostics = budget.checkDirectory('/repo', [
          '.dandori',
          overLimit,
        ]);
        expect(diagnostics.any((d) => d.rule == 'store.path_too_long'), isTrue);
      }
    });

    test('macOS and Linux enforce native absolute path byte limits', () {
      final macBudget = PathBudget.forPlatform(isWindows: false, isMacOS: true);
      final macDir = ['.dandori', 'plans', 'a-p-12345678'];
      // Relative with leading slash: / + 8 + / + 5 + / + 12 = 28.
      final macExact = '/${'m' * (1023 - 28 - 1)}';
      expect(macBudget.measureAbsolute(macBudget.join(macExact, macDir)), 1023);
      expect(macBudget.checkDirectory(macExact, macDir), isEmpty);
      expect(
        macBudget
            .checkDirectory('${macExact}x', macDir)
            .any((d) => d.rule == 'store.path_too_long'),
        isTrue,
      );

      final linuxBudget = PathBudget.forPlatform(
        isWindows: false,
        isMacOS: false,
      );
      final linuxExact = '/${'l' * (4095 - 28 - 1)}';
      expect(
        linuxBudget.measureAbsolute(linuxBudget.join(linuxExact, macDir)),
        4095,
      );
      expect(linuxBudget.checkDirectory(linuxExact, macDir), isEmpty);
      expect(
        linuxBudget
            .checkDirectory('${linuxExact}x', macDir)
            .any((d) => d.rule == 'store.path_too_long'),
        isTrue,
      );
    });
  });
}
